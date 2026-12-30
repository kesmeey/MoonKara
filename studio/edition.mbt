///|
priv struct EditionDesk {
  base : @workspace.Session
  choices : Array[@moonkara.Placement]
  chosen : Array[Bool]
  signal : Bytes
  level : @audio.Envelope
  peaks : Array[Int32]
  full : Bool
  redo : Bool
  mut tab : String
  mut problem : Bool
  mut projected : @workspace.Session
  mut cuts : Array[@moonkara.PauseSplit]
  mut split : Array[Bool]
  mut gaps : Array[@live.VocalGap]
  mut stale : Bool
}

///|
fn Studio::edition_start(self : Studio, full : Bool) -> Unit {
  let d = self.live
  let l = self.locale
  guard d.running.is_empty() && d.mix is Some(mix) && d.signal() is Some(signal) else {
    return
  }
  if full && (!self.ready || !self.singing) {
    return
  }
  if (d.edition is Some(_) || !d.pairs.is_empty() || d.accepts.contains(true)) &&
    !session_confirm(
      l.pick(
        "重新分析会替换尚未应用的建议，继续吗？", "未反映の候補を置き換えますか？",
        "Replace unapplied suggestions?",
      ),
    ) {
    return
  }
  guard self.live_wave(signal) is Some(level) else {
    self.live_fail("unsupported_wav")
    return
  }
  let plan = if full {
    match
      self.view.song.plan_edition(
        self.duration,
        self.dictionary,
        notes=self.view.notes,
      ) {
      Ok(work) => Some(work)
      Err(err) => {
        text("liveStatus", l.plain_error(err))
        return
      }
    }
  } else {
    None
  }
  live_stop()
  live_cleanup()
  let generation = d.generation
  d.running = "edition"
  self.live_controls()
  live_progress(0, -1)
  let ready = fn(results : Array[@moonkara.Placement], peaks : Array[Int32]) {
    if d.generation != generation || !panel_open("liveDialog") {
      return
    }
    let base = self.active_session()
    let choices = results.filter(p => {
      p.reprise || checked("liveRedo") || self.can_retry(p.row)
    })
    let desk : EditionDesk = {
      base,
      choices,
      chosen: choices.map(c => !c.reprise && c.score >= 60),
      signal,
      level,
      peaks,
      full,
      redo: checked("liveRedo"),
      tab: if full {
        "moves"
      } else {
        "cuts"
      },
      problem: false,
      projected: base,
      cuts: [],
      split: [],
      gaps: [],
      stale: true,
    }
    desk.recalculate()
    desk.refresh_gaps()
    d.reset_review()
    d.edition = Some(desk)
    d.running = ""
    live_progress(0, 0)
    text(
      "liveStatus",
      l.pick(
        "分析完成。打开结果可继续检查。", "解析完了。結果を確認できます。",
        "Analysis ready. Open the results to continue.",
      ),
    )
    self.live_render(true)
    self.edition_show()
  }
  if plan is Some(work) {
    self.edition_step(work, mix, generation, ready)
  } else {
    frame(fn() { ready([], []) })
  }
}

///|
fn Studio::edition_step(
  self : Studio,
  plan : @moonkara.EditionPlan,
  mix : Bytes,
  generation : Int32,
  done : (Array[@moonkara.Placement], Array[Int32]) -> Unit,
) -> Unit {
  let d = self.live
  if d.generation != generation ||
    d.running != "edition" ||
    !panel_open("liveDialog") {
    return
  }
  while plan.next_window() is Some(w) {
    text(
      "liveStatus",
      self.locale.pick(
        "全曲匹配", "全曲を照合中", "Matching the recording",
      ) +
      " · " +
      clock(w.end_ms) +
      " / " +
      clock(self.duration),
    )
    live_progress(w.start_ms, self.duration)
    guard @audio.samples16k(mix, w.start_ms, w.end_ms) is Some(samples) else {
      if plan.push_window(None) is Err(_) {
        self.live_fail("analysis")
        return
      }
      continue
    }
    infer(samples, fn(scores) {
      if generation != d.generation ||
        d.running != "edition" ||
        !panel_open("liveDialog") {
        return
      }
      if scores.is_empty() || plan.push_window(Some(scores)) is Err(_) {
        self.cancel_speech()
        self.live_fail("inference")
      } else {
        self.edition_step(plan, mix, generation, done)
      }
    })
    return
  }
  match plan.finish() {
    Ok(data) => done(data.placements, data.peaks)
    Err(err) => {
      self.live_fail("analysis")
      text("liveStatus", self.locale.plain_error(err))
    }
  }
}

///|
fn EditionDesk::recalculate(self : EditionDesk) -> Unit {
  let changes = []
  let copies = []
  for i, p in self.choices {
    if self.chosen[i] {
      let item = (p.row, p.cue, p.weak)
      if p.reprise {
        copies.push(item)
      } else {
        changes.push(item)
      }
    }
  }
  let projected = if changes.is_empty() && copies.is_empty() {
    Ok(self.base)
  } else {
    self.base.apply_edition(changes, copies, [])
  }
  self.stale = true
  self.gaps = []
  self.cuts = []
  self.split = []
  guard projected is Ok(draft) else {
    self.problem = true
    return
  }
  self.problem = false
  self.projected = draft
  self.cuts = draft.song.pause_splits(self.level, notes=draft.notes)
  self.split = Array::make(self.cuts.length(), false)
}

///|
fn EditionDesk::result(self : EditionDesk) -> @workspace.Session? {
  guard !self.problem else { return None }
  if !self.split.contains(true) {
    return Some(self.projected)
  }
  let cuts = []
  for i, cut in self.cuts {
    if self.split[i] {
      cuts.push(cut)
    }
  }
  match self.projected.apply_edition([], [], cuts) {
    Err(_) => None
    Ok(session) => Some(session)
  }
}

///|
fn EditionDesk::refresh_gaps(self : EditionDesk) -> Unit {
  if self.stale && self.result() is Some(result) {
    self.gaps = @live.missing_vocals(
      self.signal,
      result.song.cues,
      peaks=self.peaks,
    )
    self.stale = false
  }
}

///|
fn Studio::edition_apply(self : Studio) -> Unit {
  let d = self.live
  guard d.edition is Some(desk) &&
    d.running.is_empty() &&
    self.live_key() == d.key &&
    (desk.chosen.contains(true) || desk.split.contains(true)) &&
    desk.result() is Some(next) else {
    return
  }
  live_stop()
  tool_panel("editionDialog", false)
  tool_panel("liveDialog", false)
  self.pause()
  set_checked("liveRedo", false)
  self.commit_snapshot(
    {
      ..self.view,
      song: next.song,
      notes: next.notes,
      row: next.row,
      unit: next.unit,
    },
    evidence=next.evidence.weak,
    estimated=next.evidence.estimated,
  )
  d.reset_review()
  notify(
    self.locale.pick(
      "已更新当前轨道，可一次撤销。", "現在のトラックに反映しました。一括で元に戻せます。",
      "Track updated. Undo restores the previous version.",
    ),
  )
}

///|
fn EditionDesk::save_report(self : EditionDesk) -> Unit {
  self.refresh_gaps()
  let locations : Array[Json] = []
  for i, p in self.choices {
    locations.push({
      "row": @json.to_json(p.row),
      "reprise": @json.to_json(p.reprise),
      "selected": @json.to_json(self.chosen[i]),
      "old_ms": @json.to_json(self.base.song.cues[p.row].start_ms),
      "start_ms": @json.to_json(p.cue.start_ms),
      "end_ms": @json.to_json(p.cue.end_ms),
      "marks_ms": @json.to_json(p.cue.marks.map(m => m.start_ms)),
      "score": @json.to_json(p.score),
      "partial_reading": @json.to_json(p.partial_reading),
    })
  }
  let json : Json = {
    "format": "MoonKara.Edition",
    "version": 1,
    "whole_song": @json.to_json(self.full),
    "locations": @json.to_json(locations),
    "splits": @json.to_json(self.cuts),
    "split_selected": @json.to_json(self.split),
    "gaps": @json.to_json(self.gaps),
  }
  save("MoonKara.edition.json", json.stringify())
}
