///|
/// Only regular files are passed to FFmpeg. Reject URL schemes, network
/// shares and alternate data streams before even trying to open them.
fn local_path(path : String) -> Bool {
  let name = path.replace_all(old="\\", new="/")
  guard !name.is_empty() &&
    !name.has_prefix("//") &&
    !name.contains_char('\u0000') else {
    return false
  }
  match name.split_once(":") {
    None => true
    Some((drive, tail)) =>
      drive.length() == 1 &&
      drive.iter().next() is Some(c) &&
      c.is_ascii_alphabetic() &&
      tail.has_prefix("/") &&
      !tail.has_prefix("//") &&
      !tail.contains(":")
  }
}

///|
/// Media is one absolute argv item. The ass filter sees a fixed basename,
/// never user-supplied filter syntax, Windows drive letters or punctuation.
fn burn_args(media : String, wav~ : Bool) -> Array[String] {
  let args = [
    "-nostdin", "-hide_banner", "-loglevel", "error", "-n", "-xerror", "-abort_on",
    "empty_output+empty_output_stream", "-protocol_whitelist", "file", "-format_whitelist",
    "wav,mov,mp4,m4a,3gp,3g2,mj2,matroska,webm,avi,mpeg,mpegts,flv", "-i", media,
  ]
  if wav {
    // Disable encoder lookahead so the infinite color source cannot add
    // delayed frames after -shortest reaches the end of the WAV.
    args.append([
      "-f", "lavfi", "-i", "color=c=0x121724:s=1920x1080:r=24", "-map", "1:v:0",
      "-map", "0:a:0", "-shortest", "-tune", "zerolatency",
    ])
  } else {
    args.append(["-map", "0:V:0", "-map", "0:a:0?"])
  }
  args.append([
    "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2,ass=caption.ass", "-c:v", "libx264", "-preset",
    "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
    "-movflags", "+faststart", "movie.mp4",
  ])
  args
}

///|
/// Keep temporary files on the destination volume for a no-replace rename.
/// Cleanup runs before the caller reports a failure and exits the process.
async fn encode_movie(
  ffmpeg : String,
  media : String,
  subtitles : String,
  output : String,
) -> Unit {
  let input = @fs.realpath(media)
  let program = if ffmpeg.contains_any(chars="/\\") {
    @fs.realpath(ffmpeg)
  } else {
    ffmpeg
  }
  let parent = @path.Path(output).dirname().to_string()
  let suffix = match @env.rand(12) {
    Some(bytes) =>
      bytes
      .iter()
      .map(b => b.to_int().to_string(radix=16).pad_start(2, '0'))
      .join("")
    None => @env.now().to_string()
  }
  let stage = "\{parent}/.moonkara-\{suffix}"
  @fs.mkdir(stage, permission=0o700)
  defer @fs.remove(stage)
  let caption = "\{stage}/caption.ass"
  let movie = "\{stage}/movie.mp4"
  defer @fs.remove(caption, allow_missing=true)
  defer @fs.remove(movie, allow_missing=true)
  @fs.write_binary(caption, @fs.read_binary(subtitles), create_mode=CreateNew)
  let args = burn_args(input, wav=media.to_lower().has_suffix(".wav"))
  ignore(
    @process.run(program, args, cwd=stage, stdin=Empty, accepted_exit_code=code => {
      code == 0
    }),
  )
  @fs.rename(movie, output, replace=false)
}

///|
async fn burn(
  locale : @ui.Locale,
  media : String,
  subtitles : String,
  output : String,
) -> Unit {
  guard local_path(media) &&
    local_path(subtitles) &&
    local_path(output) &&
    subtitles.to_lower().has_suffix(".ass") &&
    output.to_lower().has_suffix(".mp4") else {
    stop(
      locale.pick(
        "请选择本地视频或 WAV、.ass 字幕和新的 .mp4 输出路径",
        "ローカルの動画または WAV、.ass 字幕、新しい .mp4 出力先を指定してください",
        "Choose a local video or WAV, .ass subtitles and a new .mp4 output path",
      ),
      2,
    )
    return
  }
  if (@fs.exists(output) catch { _ => false }) {
    stop(
      locale.pick(
        "输出已存在", "出力先が既に存在します", "Output already exists",
      ) +
      " · " +
      output,
      1,
    )
    return
  }
  for path in [media, subtitles] {
    guard (@fs.kind(path) catch { _ => @fs.Unknown }) is Regular else {
      stop(
        locale.pick(
          "无法读取本地文件", "ローカルファイルを読み込めません",
          "Cannot read local file",
        ) +
        " · " +
        path,
        1,
      )
      return
    }
  }
  let ffmpeg = @env.get_env_var("MOONKARA_FFMPEG").unwrap_or("ffmpeg")
  encode_movie(ffmpeg, media, subtitles, output) catch {
    @process.CommandFailed(code, ..) => {
      stop(
        locale.pick(
          "FFmpeg 烧录失败，退出码 ", "FFmpeg 書き出し失敗、終了コード ",
          "FFmpeg export failed with exit code ",
        ) +
        code.to_string(),
        1,
      )
      return
    }
    err => {
      let hint = locale.pick(
        "烧录失败。请检查输入文件、输出目录及 FFmpeg（可设置 MOONKARA_FFMPEG）",
        "書き出しに失敗しました。入力ファイル、出力先、FFmpeg（MOONKARA_FFMPEG）を確認してください",
        "Video export failed. Check inputs, output folder and FFmpeg (MOONKARA_FFMPEG)",
      )
      stop("\{hint}\n\{err}", 1)
      return
    }
  }
  @stdio.stdout.text.write(
    locale.pick(
      "已生成视频", "動画を書き出しました", "Video exported",
    ) +
    " · " +
    output +
    "\n",
  )
}
