///|
fn Studio::media_labels(self : Studio) -> Unit {
  title(
    "load",
    self.locale.pick(
      "载入音频或带声音的视频（WAV、MP3、FLAC、MP4 等）", "音声または音声付き動画を開く（WAV・MP3・FLAC・MP4 など）",
      "Open audio or a video with sound (WAV, MP3, FLAC, MP4 and more)",
    ),
  )
}

///|
extern "js" fn media_cancel() -> Unit =
  #| () => document.getElementById("wav").cancelRead?.()

///|
/// Web Audio supplies planar float samples. Defer any change to the current
/// audio, playback, or cached stems until a complete valid track is ready.
extern "js" fn pick_media(
  loading : String,
  direct : (String, Bytes) -> Bool,
  decoded : (String, Int32, FixedArray[Float], FixedArray[Float]) -> Bool,
  video : (String) -> Unit,
  failed : (String) -> Unit,
) -> Unit =
  #| (loading, direct, decoded, video, failed) => {
  #|   const input = document.getElementById("wav");
  #|   const button = document.getElementById("load");
  #|   const label = document.getElementById("wavName");
  #|   input.value = "";
  #|   input.onchange = async () => {
  #|     const file = input.files[0];
  #|     if (!file) return;
  #|     input.value = "";
  #|     input.cancelRead?.();
  #|     if (file.size > 256 * 1024 * 1024) return failed("too_large");
  #|     const previous = label.textContent;
  #|     const timer = setTimeout(() => { label.textContent = loading; }, 150);
  #|     const cancel = () => {
  #|       clearTimeout(timer);
  #|       if (label.textContent === loading) label.textContent = previous;
  #|       button.removeAttribute("aria-busy");
  #|       input.cancelRead = null;
  #|     };
  #|     input.cancelRead = cancel;
  #|     const active = () => input.cancelRead === cancel;
  #|     button.setAttribute("aria-busy", "true");
  #|     try {
  #|       const header = String.fromCharCode(...new Uint8Array(await file.slice(0, 12).arrayBuffer()));
  #|       if (!active()) return;
  #|       let source;
  #|       if (header.startsWith("RIFF") && header.endsWith("WAVE")) {
  #|         source = await file.arrayBuffer();
  #|         if (!active() || direct(file.name, new Uint8Array(source))) return;
  #|       }
  #|       // Check the duration when the browser can obtain it cheaply. A
  #|       // missing estimate is OK; the exact PCM budget is checked below.
  #|       const probe = document.createElement("video");
  #|       let picture = false;
  #|       const url = URL.createObjectURL(file);
  #|       try {
  #|         probe.preload = "metadata";
  #|         await new Promise(resolve => {
  #|           const id = setTimeout(resolve, 2500);
  #|           probe.onloadedmetadata = probe.onerror = () => { clearTimeout(id); resolve(); };
  #|           probe.src = url;
  #|         });
  #|         if (!active()) return;
  #|         picture = probe.videoWidth > 0 && probe.videoHeight > 0;
  #|         // Even a mono track at 44.1 kHz needs two bytes per frame.
  #|         if (Number.isFinite(probe.duration) && probe.duration * 44100 * 2 > 128 * 1024 * 1024)
  #|           return failed("too_long");
  #|       } finally {
  #|         probe.removeAttribute("src");
  #|         probe.load();
  #|         URL.revokeObjectURL(url);
  #|       }
  #|       source ??= await file.arrayBuffer();
  #|       if (!active()) return;
  #|       const context = new OfflineAudioContext(2, 1, 44100);
  #|       const audio = await context.decodeAudioData(source);
  #|       if (!active()) return;
  #|       if (audio.numberOfChannels > 2) return failed("channels");
  #|       const accepted = decoded(file.name, audio.sampleRate, audio.getChannelData(0),
  #|         audio.numberOfChannels === 2 ? audio.getChannelData(1) : new Float32Array(0));
  #|       if (accepted && picture) video(URL.createObjectURL(file));
  #|     } catch {
  #|       if (active()) failed("decode");
  #|     } finally {
  #|       if (active()) cancel();
  #|     }
  #|   };
  #|   input.click();
  #| }

///|
extern "js" fn media_ready() -> Unit =
  #| () => document.getElementById("wav").dispatchEvent(new Event("media-ready"))

///|
fn Studio::media_error(self : Studio, code : String) -> Unit {
  let l = self.locale
  notify(
    match code {
      "too_large" =>
        l.pick(
          "文件超过 256 MiB。请先截取片段或用 extract 提取音轨。",
          "ファイルが 256 MiB を超えています。短くするか、extract で音声を抽出してください。",
          "File exceeds 256 MiB. Trim it or use extract to get the audio track.",
        )
      "too_long" =>
        l.pick(
          "解码后的音频超过 128 MiB。请缩短音频再导入。", "デコード後の音声が 128 MiB を超えます。短くしてから開いてください。",
          "Decoded audio exceeds 128 MiB. Trim the recording before importing.",
        )
      "channels" =>
        l.pick(
          "仅支持单声道或双声道。请用 extract 转为双声道 WAV。",
          "モノラルまたはステレオに対応しています。extract でステレオ WAV に変換してください。",
          "Use extract to convert multichannel audio to a stereo WAV.",
        )
      _ =>
        l.pick(
          "未能解码音轨。请确认文件含有音频，或用 extract 转为 WAV。",
          "音声を開けません。音声トラックを確認するか、extract で WAV に変換してください。",
          "Cannot decode audio. Check the soundtrack or use extract to convert to WAV.",
        )
    },
  )
}

///|
fn Studio::wire_media(self : Studio) -> Unit {
  // A late decoder result must never replace the input of a running job.
  on("stems", "click", media_cancel)
  let install = fn(name, data) {
    self.replace_video("")
    self.load_wave(name, data)
    hide("notice", true)
    media_ready()
  }
  on("load", "click", fn() {
    pick_media(
      self.locale.pick("正在载入…", "読み込み中…", "Loading…"),
      fn(name, data) {
        guard data.has_prefix(b"RIFF") &&
          data.length() >= 12 &&
          data[8:].has_prefix(b"WAVE") else {
          return false
        }
        match @audio.parse_wave(data) {
          Ok(_) => {
            install(name, data)
            true
          }
          Err("unsupported_wav") => false
          Err(code) => {
            notify(self.locale.reason(code))
            true
          }
        }
      },
      fn(name, rate, left, right) {
        let result = if right.is_empty() {
          @audio.encode_wav(left, rate)
        } else {
          @audio.encode_wav(left, rate, right~)
        }
        match result {
          Ok(data) => {
            install(name, data)
            true
          }
          Err(code) => {
            self.media_error(code)
            false
          }
        }
      },
      fn(url) { self.replace_video(url) },
      fn(code) { self.media_error(code) },
    )
  })
}
