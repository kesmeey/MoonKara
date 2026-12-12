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
priv enum MediaTask {
  Burn(String)
  Extract
}

///|
/// Only demux local audio and video formats. Playlist and network inputs
/// are deliberately absent. The absolute source path is one argv item.
fn media_input(media : String) -> Array[String] {
  [
    "-nostdin", "-hide_banner", "-loglevel", "error", "-n", "-xerror", "-abort_on",
    "empty_output+empty_output_stream", "-protocol_whitelist", "file", "-format_whitelist",
    "wav,mov,mp4,m4a,3gp,3g2,mj2,matroska,webm,avi,mpeg,mpegts,flv,mp3,flac,ogg,aac,aiff,asf,ape,wv",
    "-i", media,
  ]
}

///|
fn extract_args(media : String) -> Array[String] {
  let args = media_input(media)
  args.append([
    "-map", "0:a:0", "-vn", "-sn", "-dn", "-map_metadata", "-1", "-map_chapters",
    "-1", "-ac", "2", "-ar", "44100", "-c:a", "pcm_s16le", "audio.wav",
  ])
  args
}

///|
/// The ass filter sees a fixed basename, never user-supplied filter syntax,
/// Windows drive letters or punctuation.
fn burn_args(media : String, wav~ : Bool) -> Array[String] {
  let args = media_input(media)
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
async fn staging_directory(parent : String) -> String {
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
  stage
}

///|
/// Cleanup runs before the caller reports a failure and exits the process.
async fn encode_media(
  ffmpeg : String,
  media : String,
  task : MediaTask,
  output : String,
) -> Unit {
  let input = @fs.realpath(media)
  let program = if ffmpeg.contains_any(chars="/\\") {
    @fs.realpath(ffmpeg)
  } else {
    ffmpeg
  }
  let stage = staging_directory(@path.Path(output).dirname().to_string())
  defer @fs.remove(stage)
  let caption = "\{stage}/caption.ass"
  let artifact = if task is Extract {
    "\{stage}/audio.wav"
  } else {
    "\{stage}/movie.mp4"
  }
  defer @fs.remove(caption, allow_missing=true)
  defer @fs.remove(artifact, allow_missing=true)
  let args = match task {
    Burn(subtitles) => {
      @fs.write_binary(
        caption,
        @fs.read_binary(subtitles),
        create_mode=CreateNew,
      )
      burn_args(input, wav=media.to_lower().has_suffix(".wav"))
    }
    Extract => extract_args(input)
  }
  ignore(
    @process.run(program, args, cwd=stage, stdin=Empty, accepted_exit_code=code => {
      code == 0
    }),
  )
  @fs.rename(artifact, output, replace=false)
}

///|
async fn export_media(
  locale : @ui.Locale,
  media : String,
  task : MediaTask,
  output : String,
) -> Unit {
  let inputs = [media]
  let valid = match task {
    Burn(subtitles) => {
      inputs.push(subtitles)
      subtitles.to_lower().has_suffix(".ass") &&
      output.to_lower().has_suffix(".mp4")
    }
    Extract => output.to_lower().has_suffix(".wav")
  }
  guard valid && local_path(output) && inputs.all(local_path) else {
    stop(
      match task {
        Extract =>
          locale.pick(
            "请选择本地音视频文件和新的 .wav 输出路径", "ローカルの音声または動画と新しい .wav 出力先を指定してください",
            "Choose a local audio or video file and a new .wav output path",
          )
        Burn(_) =>
          locale.pick(
            "请选择本地视频或 WAV、.ass 字幕和新的 .mp4 输出路径",
            "ローカルの動画または WAV、.ass 字幕、新しい .mp4 出力先を指定してください",
            "Choose a local video or WAV, .ass subtitles and a new .mp4 output path",
          )
      },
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
  for path in inputs {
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
  encode_media(ffmpeg, media, task, output) catch {
    @process.CommandFailed(code, ..) => {
      stop(
        locale.pick(
          "FFmpeg 导出失败，退出码 ", "FFmpeg 書き出し失敗、終了コード ",
          "FFmpeg export failed with exit code ",
        ) +
        code.to_string(),
        1,
      )
      return
    }
    err => {
      let hint = locale.pick(
        "导出失败。请检查输入文件、输出目录及 FFmpeg（可设置 MOONKARA_FFMPEG）",
        "書き出しに失敗しました。入力ファイル、出力先、FFmpeg（MOONKARA_FFMPEG）を確認してください",
        "Export failed. Check inputs, output folder and FFmpeg (MOONKARA_FFMPEG)",
      )
      stop("\{hint}\n\{err}", 1)
      return
    }
  }
  let message = match task {
    Extract =>
      locale.pick(
        "已提取音频", "音声を抽出しました", "Audio extracted",
      )
    Burn(_) =>
      locale.pick(
        "已生成视频", "動画を書き出しました", "Video exported",
      )
  }
  @stdio.stdout.text.write("\{message} · \{output}\n")
}
