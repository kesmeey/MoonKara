///|
#derive(ToJson)
priv struct LiveResult {
  row : Int32
  choice : String
  decision : @moonkara.Decision
  mix_score : Int32?
  voice_score : Int32?
  mix_ms : Array[Int32]
  voice_ms : Array[Int32]
  recovery : String?
  recovery_ms : Array[Int32]
}

///|
fn live_times(c : @moonkara.Candidate?) -> Array[Int32] {
  guard c is Some(v) else { return [] }
  v.cue.marks.map(m => m.start_ms) + [v.cue.end_ms]
}

///|
fn Studio::save_live(self : Studio) -> Unit {
  let d = self.live
  let results : Array[LiveResult] = d.pairs.map(p => {
    row: p.row,
    choice: p.pick,
    decision: p.compare(),
    mix_score: p.a.map(c => c.score),
    voice_score: p.b.map(c => c.score),
    mix_ms: live_times(p.a),
    voice_ms: live_times(p.b),
    recovery: p.recovery.map(_ => p.recovery_kind),
    recovery_ms: live_times(p.recovery),
  })
  let accepted = []
  for i, v in d.accepts {
    if v {
      accepted.push(d.tails[i].row)
    }
  }
  let json : Json = {
    "format": "MoonKara.LiveReview",
    "version": 1,
    "threshold_ms": @json.to_json(live_threshold()),
    "dereverb": @json.to_json(d.processed),
    "active": @json.to_json(self.mixer.active),
    "skipped": @json.to_json(d.skipped),
    "lines": @json.to_json(results),
    "scanned": @json.to_json(d.scanned),
    "events": @json.to_json(d.events),
    "tails": @json.to_json(d.tails),
    "approved_tails": @json.to_json(accepted),
  }
  save("MoonKara.live.json", json.stringify())
}

///|
fn Studio::live_choose(self : Studio, op : String, i : Int32) -> Unit {
  let d = self.live
  guard d.running.is_empty() else { return }
  let (start, end, row) = match d.tab {
    "timing" => {
      guard d.pairs.get(i) is Some(p) else { return }
      if op is ("mix" | "voice" | "none") ||
        (op == p.recovery_kind && p.recovery is Some(_)) {
        if p.pick != op {
          p.pick = op
          if d.scanned {
            d.scanned = false
            d.events = []
            d.tails = []
            d.accepts = []
            text(
              "liveStatus",
              self.locale.pick(
                "已换候选，请重新扫描尾音。", "候補が変わりました。再解析してください。",
                "Source changed. Rescan releases.",
              ),
            )
          }
          self.live_render(false)
        }
        return
      }
      let c = self.view.song.cues[p.row]
      (c.start_ms, self.view.song.window_end(p.row).unwrap_or(c.end_ms), p.row)
    }
    "tails" => {
      guard d.tails.get(i) is Some(t) else { return }
      if op == "tail" {
        d.accepts[i] = !d.accepts[i]
        self.live_controls()
        return
      }
      (t.old_ms - 1000, t.end_ms + 350, t.row)
    }
    _ => {
      guard d.events.get(i) is Some(v) else { return }
      (v.start_ms, v.end_ms, v.row)
    }
  }
  if op == "jump" {
    tool_panel("liveDialog", false)
    if row >= 0 {
      self.choose(row)
    }
    self.seek(start.max(0), follow=false)
    return
  }
  let input = if op == "listenA" { d.mix } else { d.signal() }
  if input is Some(wav) {
    live_stop()
    live_preview(wav, (start - 180).max(0), end + 200, live_stop)
  }
}

///|
fn Studio::wire_live(self : Studio) -> Unit {
  self.wire_edition()
  let d = self.live
  on("wav", "media-ready", fn() { d.clear_live() })
  on("detach", "click", fn() { d.clear_live() })
  on("liveOpen", "click", fn() {
    self.pause()
    media_cancel()
    self.live_sources()
    text("liveStatus", "")
    live_progress(0, 0)
    if d.edition is Some(previous) {
      set_checked("liveRedo", previous.redo)
    } else if d.pairs.is_empty() {
      set_checked("liveRedo", false)
    }
    self.live_render(true)
    tool_panel("liveDialog", true)
  })
  on("liveClose", "click", fn() { tool_panel("liveDialog", false) })
  on("liveDialog", "close", fn() { self.live_cancel() })
  on("liveCancel", "click", fn() { self.live_cancel() })
  on("liveStop", "click", live_stop)
  on("liveLoadVoice", "click", fn() { self.live_load() })
  on("liveSeparate", "click", fn() {
    tool_panel("liveDialog", false)
    open_separation()
  })
  for id in ["liveMixPlay", "liveVoicePlay", "liveDryPlay"] {
    on(id, "click", fn() {
      let selected = match id {
        "liveVoicePlay" => d.stem
        "liveDryPlay" => d.dry
        _ => d.mix
      }
      if selected is Some(wav) {
        live_stop()
        live_preview(wav, self.view.ms, self.view.ms + 7000, live_stop)
      }
    })
  }
  on("liveStrength", "input", fn() {
    if !d.running.is_empty() {
      return
    }
    live_stop()
    live_cleanup()
    d.processed = 0
    d.dry = None
    d.reset_review()
    text(
      "liveStatus",
      self.locale.pick(
        "重新扫描或对齐可应用当前强度。", "再解析または同期で反映します。",
        "Scan or align to apply this strength.",
      ),
    )
    self.live_render(true)
  })
  on("liveDrySave", "click", fn() {
    if d.dry is Some(wav) {
      download_stem("MoonKara-dry.wav", wav)
    }
  })
  on("liveModel", "click", fn() {
    if self.ready {
      self.cancel_speech()
      self.live_controls()
      return
    }
    launch(
      fn() {
        d.running = "model"
        live_progress(0, -1)
        self.live_controls()
        text(
          "liveStatus",
          self.locale.pick(
            "正在加载歌声模型…", "モデル読込中…", "Loading model…",
          ),
        )
      },
      fn(err, singing) {
        if !err.is_empty() || !singing {
          self.cancel_speech()
          self.live_fail("wrong_model")
          return
        }
        self.ready = true
        self.singing = true
        d.running = ""
        live_progress(0, 0)
        text("liveStatus", "NextFire · CC BY-NC-SA 4.0")
        self.live_controls()
      },
    )
  })
  on("liveRedo", "change", fn() {
    if !checked("liveRedo") && d.edition is Some(previous) && previous.redo {
      if !session_confirm(
          self.locale.pick(
            "重新保护已打点行会清除跨版本候选，继续吗？", "既存時刻を保護し、照合結果を破棄しますか？",
            "Protect timed lines and discard the version review?",
          ),
        ) {
        set_checked("liveRedo", true)
        return
      }
      d.edition = None
      text("liveStatus", "")
      self.live_controls()
    }
    if checked("liveRedo") || !d.pairs.any(p => !self.can_retry(p.row)) {
      return
    }
    if !session_confirm(
        self.locale.pick(
          "移除已有打点行的候选并清除尾音选择？原项目不变。",
          "既存時刻のある行の候補と語尾の選択を解除しますか？元のプロジェクトは変わりません。",
          "Discard proposals for already timed lines and clear release selections? The original project will stay unchanged.",
        ),
      ) {
      set_checked("liveRedo", true)
      return
    }
    let remaining = d.pairs.filter(p => self.can_retry(p.row))
    let skipped = d.skipped + d.pairs.length() - remaining.length()
    d.reset_review()
    d.pairs = remaining
    d.skipped = skipped
    text(
      "liveStatus",
      self.locale.pick(
        "已有打点已保护。请重新扫描尾音。", "既存時刻を保護しました。語尾を再解析してください。",
        "Timed lines are protected. Rescan releases.",
      ),
    )
    self.live_render(true)
  })
  on("liveRun", "click", fn() { self.live_prepare(true) })
  on("liveScan", "click", fn() { self.live_prepare(false) })
  for
    (id, tab) in [
      ("liveTimingTab", "timing"),
      ("liveTailsTab", "tails"),
      ("liveEventsTab", "events"),
    ] {
    on(id, "click", fn() {
      d.tab = tab
      self.live_render(true)
    })
  }
  for id in ["liveFlagged", "liveThreshold"] {
    on(id, "change", fn() { self.live_render(true) })
  }
  live_action((op, i) => self.live_choose(op, i))
  on("liveSave", "click", fn() { self.save_live() })
  on("liveCompareSave", "click", fn() { self.live_pair_export() })
  on("liveApply", "click", fn() { self.live_apply() })
}

///|
extern "js" fn open_separation() -> Unit =
  #| () => document.getElementById("stems").click()
