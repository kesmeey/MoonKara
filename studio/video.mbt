///|
priv enum VideoMode {
  Absent
  Original
  Landscape
}

///|
/// Only the PCM player is audible. The picture is attached to the file chosen
/// in the media picker, so switching to a stem keeps its original frames.
extern "js" fn video_source(url : String) -> Unit =
  #| url => {
  #|   const v = document.getElementById("movie");
  #|   if (v.hasAttribute("src")) {
  #|     const previous = v.src;
  #|     v.pause();
  #|     v.removeAttribute("src");
  #|     v.load();
  #|     URL.revokeObjectURL(previous);
  #|   }
  #|   v.parentElement.style.removeProperty("--ratio");
  #|   v.muted = true;
  #|   if (url) v.src = url;
  #| }

///|
/// Seek exactly while paused. During playback avoid repeatedly starting a
/// slow keyframe seek. Correct drift against the active PCM track.
extern "js" fn video_clock(ms : Int32, running : Bool) -> Unit =
  #| (ms, running) => {
  #|   const v = document.getElementById("movie");
  #|   if (!running) v.pause();
  #|   if (!v.readyState || v.error) return;
  #|   const time = Math.min(ms / 1000, Number.isFinite(v.duration) ? v.duration : Infinity);
  #|   const drift = Math.abs(v.currentTime - time);
  #|   if (running ? (!v.seeking && drift > 0.09) : drift > 0.0005) v.currentTime = time;
  #|   if (running && v.paused && time < v.duration) {
  #|     const src = v.src;
  #|     v.play().catch(error => {
  #|       if (error.name !== "AbortError" && v.src === src && !v.hidden)
  #|         v.dispatchEvent(new Event("preview-failed"));
  #|     });
  #|   }
  #| }

///|
extern "js" fn video_events(ready : () -> Unit, failed : () -> Unit) -> Unit =
  #| (ready,failed) => {
  #|   const v = document.getElementById("movie");
  #|   v.onloadedmetadata = () => {
  #|     if (!v.hasAttribute("src") || !v.readyState) return;
  #|     if (!v.videoWidth || !v.videoHeight) return failed();
  #|     v.parentElement.style.setProperty("--ratio", String(v.videoWidth / v.videoHeight));
  #|     ready();
  #|   };
  #|   v.onerror = () => { if (v.error && v.hasAttribute("src")) failed(); };
  #|   v.addEventListener("preview-failed", () => failed());
  #| }

///|
fn Studio::sync_video(self : Studio) -> Unit {
  if self.video is Original {
    video_clock(self.view.ms, self.playing)
  }
}

///|
fn Studio::video_labels(self : Studio) -> Unit {
  let l = self.locale
  let active = self.video is Original
  hide("movie", !active)
  hide("movieToggle", self.video is Absent)
  attr("scene", "data-original", active.to_string())
  attr("movieToggle", "aria-pressed", active.to_string())
  text("movieLabel", l.pick("原视频", "元の動画", "Video"))
  title(
    "movieToggle",
    if active {
      l.pick(
        "切换到夜景背景", "夜景に切り替え", "Show the night backdrop",
      )
    } else {
      l.pick(
        "显示原视频", "元の動画を表示", "Show the original video",
      )
    },
  )
  text(
    "mode",
    if active {
      l.pick("视频预览", "動画プレビュー", "Video preview")
    } else if self.wav is Some(_) {
      l.pick("音频试听", "音声プレビュー", "Audio preview")
    } else {
      l.pick("静音预览", "無音プレビュー", "Silent preview")
    },
  )
}

///|
fn Studio::replace_video(self : Studio, url : String) -> Unit {
  if self.video is Absent && url.is_empty() {
    return
  }
  video_source(url)
  self.video = if url.is_empty() { Absent } else { Original }
  self.video_labels()
}

///|
fn Studio::wire_video(self : Studio) -> Unit {
  video_events(fn() { self.sync_video() }, fn() {
    self.replace_video("")
    notify(
      self.locale.pick(
        "视频画面无法播放，仍可试听音轨。", "映像を再生できません。音声は引き続き使用できます。",
        "Picture unavailable. The audio track is still usable.",
      ),
    )
  })
  on("movieToggle", "click", fn() {
    match self.video {
      Absent => return
      Original => {
        video_clock(self.view.ms, false)
        self.video = Landscape
      }
      Landscape => self.video = Original
    }
    self.video_labels()
    self.sync_video()
  })
}
