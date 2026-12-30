///|
priv enum LiveTask {
  Analyze(String)
  Suppress
}

///|
priv struct LiveRequest {
  task : LiveTask
  voice : String
  dest : String
  strength : Int32
}

///|
#derive(ToJson)
priv struct LiveReport {
  format : String
  version : Int32
  active : Int32
  sample_rate : Int32
  channels : Int32
  duration_ms : Int32
  dereverb : Int32
  events : Array[@live.Event]
  tails : Array[@moonkara.TailSuggestion]
  splits : Array[@moonkara.PauseSplit]
  gaps : Array[@live.VocalGap]
}

///|
fn live_strength(raw : String) -> Int32? {
  guard !raw.is_empty() && raw.length() <= 3 else { return None }
  let mut value = 0
  for c in raw {
    guard c.is_ascii_digit() else { return None }
    value = 10 * value + (c.to_int() - '0'.to_int())
  }
  if value <= 100 {
    Some(value)
  } else {
    None
  }
}

///|
fn live_args(args : ArrayView[String]) -> LiveRequest? {
  let (task, voice, dest, strength) = match args {
    ["live", file, wav, json] => (Analyze(file), wav, json, Some(0))
    ["live", file, wav, json, "--dereverb", value] =>
      (Analyze(file), wav, json, live_strength(value))
    ["dereverb", wav, output] => (Suppress, wav, output, Some(50))
    ["dereverb", wav, output, value] =>
      (Suppress, wav, output, live_strength(value))
    _ => return None
  }
  guard local_path(voice) &&
    voice.to_lower().has_suffix(".wav") &&
    local_path(dest) &&
    strength is Some(level) else {
    return None
  }
  match task {
    Analyze(file) =>
      if !local_path(file) ||
        !file.to_lower().has_suffix(".json") ||
        !dest.to_lower().has_suffix(".json") {
        return None
      }
    Suppress => if !dest.to_lower().has_suffix(".wav") { return None }
  }
  Some({ task, voice, dest, strength: level, })
}

///|
async fn live_project(
  l : @ui.Locale,
  project : String,
) -> Result[@workspace.Mix, String] {
  let invalid = l.pick(
    "请使用有效的本地 MoonKara 项目文件（最大 16 MiB）。", "16 MiB 以下の有効なローカルプロジェクトを指定してください。",
    "Choose a valid local MoonKara project up to 16 MiB.",
  )
  guard (@fs.kind(project) catch { _ => @fs.Unknown }) is Regular &&
    (@fs.file_size(project) catch { _ => return Err(invalid) }) <= 16777216L &&
    @workspace.decode_mix(
      @fs.read_text(project) catch {
        _ => return Err(invalid)
      },
    )
    is Ok(mix) else {
    return Err(invalid)
  }
  Ok(mix)
}

///|
fn live_report(
  mix : @workspace.Mix,
  signal : Bytes,
  wave : @audio.Wave,
  strength : Int32,
) -> LiveReport {
  let track = mix.tracks[mix.active].session
  let (events, tails) = @live.scan(
    signal,
    track.song,
    locked=track.notes.locked,
  )
  let frames = (wave.pcm.length() / wave.stride).to_int64()
  let hz = wave.rate.to_int64()
  {
    format: "MoonKara.Live",
    version: 1,
    active: mix.active,
    sample_rate: wave.rate,
    channels: wave.stride / 2,
    duration_ms: ((frames * 1000L + hz - 1L) / hz).to_int(),
    dereverb: strength,
    events,
    tails,
    splits: match @audio.decode_wav(signal) {
      Ok(level) => track.song.pause_splits(level, notes=track.notes)
      Err(_) => []
    },
    gaps: @live.missing_vocals(signal, track.song.cues),
  }
}

///|
/// Both outputs are staged on the destination volume. The final rename
/// must also refuse replacement if another export won the race.
async fn live_run(l : @ui.Locale, req : LiveRequest) -> Result[String, String] {
  let dest = req.dest
  let occupied = l.pick(
      "输出已存在", "出力先が既に存在します", "Output already exists",
    ) +
    " · " +
    dest
  if (@fs.exists(dest) catch { _ => false }) {
    return Err(occupied)
  }
  let mix = match req.task {
    Analyze(file) =>
      match live_project(l, file) {
        Ok(value) => Some(value)
        Err(msg) => return Err(msg)
      }
    Suppress => None
  }
  let invalid = l.pick(
    "请选择可读取的本地 WAV，文件不得超过 128 MiB。", "128 MiB 以下の読み込み可能なローカル WAV を選択してください。",
    "Choose a readable local WAV file up to 128 MiB.",
  )
  guard (@fs.kind(req.voice) catch { _ => @fs.Unknown }) is Regular &&
    (@fs.file_size(req.voice) catch { _ => return Err(invalid) }) <= 134217728L else {
    return Err(invalid)
  }
  let bytes = @fs.read_binary(req.voice) catch { _ => return Err(invalid) }
  let unsupported = l.pick(
    "请使用 8–96 kHz 的单声道或双声道 16 位 PCM WAV。", "8～96 kHz、モノラルまたはステレオの 16 ビット PCM WAV を指定してください。",
    "Use 8–96 kHz mono or stereo 16-bit PCM WAV.",
  )
  let wave = match @audio.parse_wave(bytes) {
    Ok(wave) if wave.rate >= 8000 && wave.rate <= 96000 => wave
    Err("invalid_wav") => return Err(l.reason("invalid_wav"))
    _ => return Err(unsupported)
  }
  if mix is Some(_) && wave.pcm.length() / wave.stride > wave.rate * 1800 {
    return Err(
      l.pick(
        "现场分析最长支持 30 分钟音频。", "ライブ解析の上限は 30 分です。",
        "Live analysis supports recordings up to 30 minutes.",
      ),
    )
  }
  let signal = if req.strength == 0 {
    bytes
  } else {
    match @dereverb.process(bytes, strength=req.strength) {
      Ok(data) => data
      Err(_) =>
        return Err(
          l.pick(
            "混响抑制失败。", "残響を抑制できませんでした。",
            "Dereverberation failed.",
          ),
        )
    }
  }
  let report = mix.map(mix => live_report(mix, signal, wave, req.strength))
  let unavailable = l.pick(
      "无法写入输出", "出力ファイルに書き込めません", "Cannot write output",
    ) +
    " · " +
    dest
  try {
    let stage = staging_directory(@path.Path(dest).dirname().to_string())
    defer @fs.remove(stage)
    let tmp = stage + "/result"
    defer @fs.remove(tmp, allow_missing=true)
    match report {
      Some(value) =>
        @fs.write_text(
          tmp,
          @json.to_json(value).stringify() + "\n",
          create_mode=CreateNew,
        )
      None => @fs.write_binary(tmp, signal, create_mode=CreateNew)
    }
    @fs.rename(tmp, dest, replace=false)
    Ok(dest)
  } catch {
    _ =>
      if (@fs.exists(dest) catch { _ => false }) {
        Err(occupied)
      } else {
        Err(unavailable)
      }
  }
}

///|
async fn live_command(l : @ui.Locale, args : ArrayView[String]) -> Unit {
  guard live_args(args) is Some(request) else {
    stop(l.help(), 2)
    return
  }
  match live_run(l, request) {
    Ok(dest) =>
      @stdio.stdout.text.write(
        l.pick("已导出", "書き出しました", "Exported") +
        " " +
        dest +
        "\n",
      )
    Err(message) => stop(message, 1)
  }
}
