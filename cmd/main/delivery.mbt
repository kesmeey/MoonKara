///|
priv struct Package {
  tracks : Array[@ass.Track]
  script : String
  notes : Array[@reading.Notes]
}

///|
async fn open_mix(l : @ui.Locale, file : String) -> Package {
  let message = l.pick(
    "请使用有效的本地 MoonKara 项目文件（最大 16 MiB）。", "16 MiB 以下の有効なローカルプロジェクトを指定してください。",
    "Choose a valid local MoonKara project up to 16 MiB.",
  )
  guard local_path(file) &&
    @fs.kind(file) is Regular &&
    @fs.file_size(file) <= 16777216L &&
    @workspace.decode_mix(@fs.read_text(file)) is Ok(mix) else {
    fail(message)
  }
  let visible = mix.tracks.filter(t => t.visible)
  if visible.any(t => !(t.session.settings.guide is Off)) &&
    load_lexicon(l) is Err(reason) {
    fail(reason)
  }
  let tracks : Array[@ass.Track] = []
  for t in visible {
    let s = t.session
    guard @reading.dictionary(s.readings) is Ok(dictionary) else {
      fail(message)
    }
    tracks.push({ cues: s.song.cues, settings: s.settings, dictionary, })
  }
  let script = @ass.render_tracks(
    tracks,
    notes=visible.map(t => t.session.notes),
  )
  { tracks, script, notes: visible.map(t => t.session.notes), }
}

///|
async fn media_path(file : String) -> String {
  guard local_path(file) && @fs.kind(file) is Regular else {
    fail("Local file required · " + file)
  }
  @fs.realpath(file)
}

///|
async fn ff(stage : String, args : Array[String]) -> @process.ProcessResult {
  let raw = @env.get_env_var("MOONKARA_FFMPEG").unwrap_or("ffmpeg")
  let cmd = if raw.contains_any(chars="/\\") { @fs.realpath(raw) } else { raw }
  let result = @process.run(
    cmd,
    args,
    cwd=stage,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    no_console_window=true,
  )
  if result.exit_code != 0 {
    fail("FFmpeg · " + result.stderr_text())
  }
  result
}

///|
async fn decode_levels(
  stage : String,
  source : String,
) -> (@audio.Envelope, Bytes) {
  let args = media_input(source)
  args.append([
    "-map", "0:a:0", "-vn", "-sn", "-dn", "-ac", "1", "-ar", "8000", "-t", "1801",
    "-c:a", "pcm_s16le", "compare.wav",
  ])
  ignore(ff(stage, args))
  let path = stage + "/compare.wav"
  defer @fs.remove(path, allow_missing=true)
  let pcm = @fs.read_binary(path)
  guard @audio.decode_wav(pcm) is Ok(env) && env.duration_ms <= 1800000 else {
    fail("Audio must be at most 30 min")
  }
  (env, pcm)
}

///|

///|
async fn sync_command(l : @ui.Locale, a : String, b : String) -> Unit {
  let stage = @fs.tmpdir(prefix="moonkara-sync")
  defer @fs.remove(stage, recursive=true)
  let first = decode_levels(stage, media_path(a))
  let second = decode_levels(stage, media_path(b))
  let report = @audio.diagnose(first.0, second.0, pcm=(first.1, second.1))
  @stdio.stdout.text.write(
    @ui.sync_summary(report, l) +
    "\n" +
    @json.to_json(report).stringify() +
    "\n",
  )
}

///|
priv struct Options {
  mut fonts : String?
  mut backing : String?
  mut harmony : String?
  mut alpha : Bool
  mut clean : Bool
}

///|
fn options(args : ArrayView[String], outputs : Bool) -> Options? {
  let o : Options = {
    fonts: None,
    backing: None,
    harmony: None,
    alpha: false,
    clean: false,
  }
  let mut i = 0
  while i < args.length() {
    let key = args[i]
    i += 1
    if key == "--fonts" && i < args.length() && o.fonts is None {
      o.fonts = Some(args[i])
      i += 1
    } else if !outputs {
      return None
    } else if key == "--alpha" && !o.alpha {
      o.alpha = true
    } else if key == "--clean" && !o.clean {
      o.clean = true
    } else if key == "--backing" && i < args.length() && o.backing is None {
      o.backing = Some(args[i])
      i += 1
    } else if key == "--harmony" && i < args.length() && o.harmony is None {
      o.harmony = Some(args[i])
      i += 1
    } else {
      return None
    }
  }
  if o.harmony is Some(_) && o.backing is None {
    return None
  }
  Some(o)
}

///|
/// Never interpolate a path supplied by the user into libass filter syntax.
async fn prepare_fonts(stage : String, folder : String?) -> String {
  guard folder is Some(dir) else { return "" }
  guard local_path(dir) && @fs.kind(dir) is Directory else {
    fail("Invalid font directory")
  }
  @fs.mkdir(stage + "/fonts")
  let mut count = 0
  let mut total = 0L
  for entry in @fs.readdir(dir) {
    let ext = @path.Path(entry).extname().to_owned().to_lower()
    if !(ext is (".otf" | ".ttf" | ".ttc" | ".otc")) {
      continue
    }
    let path = dir + "/" + entry
    if !(@fs.kind(path, follow_symlink=false) is Regular) {
      continue
    }
    total += @fs.file_size(path)
    guard total <= 268435456L && count < 128 else {
      fail("Use a dedicated font folder (128 files / 256 MiB max)")
    }
    @fs.write_binary(
      "\{stage}/fonts/f\{count}\{ext}",
      @fs.read_binary(path),
      create_mode=CreateNew,
    )
    count += 1
  }
  guard count > 0 else { fail("Missing font files") }
  ":fontsdir=fonts"
}

///|
async fn production(
  l : @ui.Locale,
  file : String,
  output : (String, String)?,
  args : ArrayView[String],
) -> Unit {
  guard options(args, output is Some(_)) is Some(o) else { fail(l.help()) }
  let pack = open_mix(l, file)
  let stage = if output is Some((_, dest)) {
    guard local_path(dest) && !@fs.exists(dest) else {
      fail(
        l.pick(
          "请指定新的输出目录", "新しい出力先を指定してください",
          "Choose a new output folder",
        ),
      )
    }
    staging_directory(@path.Path(dest).dirname().to_string())
  } else {
    @fs.tmpdir(prefix="moonkara-audit")
  }
  defer @fs.remove(stage, recursive=true, allow_missing=true)
  let fonts = prepare_fonts(stage, o.fonts)
  @fs.write_text(stage + "/caption.ass", pack.script, create_mode=CreateNew)
  let checks = inspect_pixels(pack, stage, fonts, l)
  @stdio.stdout.text.write(checks + "\n")
  guard output is Some((media, dest)) else { return }
  let input = media_path(media)
  let wav = media.to_lower().has_suffix(".wav")
  let backing = if o.backing is Some(b) { Some(media_path(b)) } else { None }
  let harmony = if o.harmony is Some(h) { Some(media_path(h)) } else { None }
  @fs.write_text(stage + "/caption.srt", @ass.captions(pack.tracks))
  @fs.write_text(stage + "/caption.vtt", @ass.captions(pack.tracks, web=true))
  let notes = StringBuilder()
  notes.write_string(checks + "\n")
  if backing is Some(music) {
    let original = decode_levels(stage, input)
    let other = decode_levels(stage, music)
    let report = @audio.diagnose(original.0, other.0, pcm=(original.1, other.1))
    let desc = @ui.sync_summary(report, l) + "\n"
    notes.write_string(desc + @json.to_json(report).stringify() + "\n")
    @stdio.stdout.text.write(desc)
  }
  let burn = burn_args(input, wav~).map(arg => {
    if arg.has_suffix("ass=caption.ass") {
      arg + fonts
    } else {
      arg
    }
  })
  ignore(ff(stage, burn))
  @fs.rename(stage + "/movie.mp4", stage + "/on-vocal.mp4", replace=false)
  if backing is Some(music) {
    ignore(ff(stage, version_args(music, None)))
    if harmony is Some(h) {
      ignore(ff(stage, version_args(music, Some(h))))
    }
  }
  if o.clean {
    let clean = if wav {
      burn_args(input, wav=true).map(arg => {
        if arg.has_suffix("ass=caption.ass") {
          "null"
        } else if arg == "movie.mp4" {
          "clean.mp4"
        } else {
          arg
        }
      })
    } else {
      let name = if input.to_lower().has_suffix(".mp4") {
        "clean.mp4"
      } else {
        "clean.mkv"
      }
      media_input(input) +
      ["-map", "0:V:0", "-map", "0:a:0?", "-c", "copy", name]
    }
    ignore(ff(stage, clean))
  }
  if o.alpha {
    // Frame timestamps, dimensions and end come from the encoded picture.
    // Replace all pixels with transparent black before drawing the subtitles.
    let alpha = media_input("on-vocal.mp4")
    alpha.append([
      "-map",
      "0:v:0",
      "-an",
      "-vf",
      "format=rgba,colorchannelmixer=rr=0:gg=0:bb=0:aa=0,ass=caption.ass:alpha=1" +
      fonts +
      ",format=argb",
      "-c:v",
      "qtrle",
      "overlay.mov",
    ])
    ignore(ff(stage, alpha))
  }
  @fs.remove(stage + "/fonts", recursive=true, allow_missing=true)
  @fs.write_text(stage + "/report.txt", notes.to_string())
  @fs.rename(stage, dest, replace=false)
  @stdio.stdout.text.write(
    l.pick("已导出", "出力完了", "Exported") + " · " + dest + "\n",
  )
}

///|
fn version_args(music : String, harmony : String?) -> Array[String] {
  let args = media_input("on-vocal.mp4")
  for path in [music] + (if harmony is Some(h) { [h] } else { [] }) {
    let another = media_input(path)
    let limit = another.search("-protocol_whitelist").unwrap()
    args.append(another[limit:].to_owned())
  }
  if harmony is Some(_) {
    args.append([
      "-filter_complex", "[1:a:0][2:a:0]amix=inputs=2:duration=longest:normalize=0,alimiter=limit=0.95:level=false:latency=true,apad[a]",
      "-map", "0:v:0", "-map", "[a]",
    ])
  } else {
    args.append(["-map", "0:v:0", "-map", "1:a:0", "-af", "apad"])
  }
  args.append([
    "-c:v",
    "copy",
    "-c:a",
    "aac",
    "-b:a",
    "192k",
    "-shortest",
    "-movflags",
    "+faststart",
    if harmony is Some(_) {
      "with-harmony.mp4"
    } else {
      "off-vocal.mp4"
    },
  ])
  args
}
