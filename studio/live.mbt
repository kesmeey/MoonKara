///|
/// Proposals live only in the current media session. Committing a review
/// creates one ordinary undo entry; no intermediate results touch the song.
priv struct Proposal {
  row : Int32
  a : @moonkara.Candidate?
  b : @moonkara.Candidate?
  recovery : @moonkara.Candidate?
  recovery_kind : String
  mut pick : String
}

///|
priv struct LiveDesk {
  mut mix : Bytes?
  mut mix_name : String
  mut stem : Bytes?
  mut stem_name : String
  mut dry : Bytes?
  mut key : String
  mut generation : Int32
  mut running : String
  mut tab : String
  mut pairs : Array[Proposal]
  mut tails : Array[@moonkara.TailSuggestion]
  mut accepts : Array[Bool]
  mut events : Array[@live.Event]
  mut scanned : Bool
  mut processed : Int32
  mut skipped : Int32
  mut edition : EditionDesk?
}

///|
fn live_desk() -> LiveDesk {
  {
    mix: None,
    mix_name: "",
    stem: None,
    stem_name: "",
    dry: None,
    key: "",
    running: "",
    generation: 0,
    tab: "timing",
    pairs: [],
    tails: [],
    accepts: [],
    events: [],
    scanned: false,
    processed: 0,
    skipped: 0,
    edition: None,
  }
}

///|
fn LiveDesk::reset_review(self : LiveDesk) -> Unit {
  self.edition = None
  self.pairs = []
  self.tails = []
  self.accepts = []
  self.events = []
  self.scanned = false
  self.skipped = 0
  self.tab = "timing"
}

///|
fn LiveDesk::set_sources(
  self : LiveDesk,
  source : Bytes,
  name : String,
  stem : Bytes?,
  stem_name : String,
) -> Unit {
  self.mix = Some(source)
  self.mix_name = name
  self.stem = stem
  self.stem_name = stem_name
  self.dry = None
  self.processed = 0
  self.reset_review()
}

///|
fn LiveDesk::clear_live(self : LiveDesk) -> Unit {
  self.mix = None
  self.stem = None
  self.dry = None
  self.processed = 0
  self.key = ""
  self.reset_review()
}

///|
fn Studio::live_key(self : Studio) -> String {
  let v = self.view
  // Exclude playhead moves and colour changes from invalidation.
  @json.to_json(
    (
      self.mixer.epoch,
      self.mixer.active,
      v.song.to_lrc(),
      self.dictionary_text,
      v.notes,
    ),
  ).stringify()
}

///|
fn LiveDesk::signal(self : LiveDesk) -> Bytes? {
  if self.dry is Some(_) {
    self.dry
  } else if self.stem is Some(_) {
    self.stem
  } else {
    self.mix
  }
}

///|
fn Proposal::chosen(self : Proposal) -> @moonkara.Candidate? {
  match self.pick {
    "mix" => self.a
    "voice" => self.b
    "context" | "estimate" if self.pick == self.recovery_kind => self.recovery
    _ => None
  }
}

///|
fn Studio::live_draft(self : Studio) -> @moonkara.Project? {
  let mut song = self.view.song
  for pair in self.live.pairs {
    if pair.chosen() is Some(candidate) {
      guard !self.view.notes.locked.contains(pair.row) &&
        (checked("liveRedo") || self.can_retry(pair.row)) &&
        song.use_live(pair.row, candidate) is Some(next) else {
        return None
      }
      song = next
    }
  }
  Some(song)
}

///|
fn Studio::live_apply(self : Studio) -> Unit {
  let l = self.locale
  let d = self.live
  guard d.running.is_empty() &&
    d.key == self.live_key() &&
    self.live_draft() is Some(draft) else {
    text(
      "liveStatus",
      l.pick(
        "歌词或读音已变化，请重新分析。", "歌詞または読みが変わりました。再解析してください。",
        "Lyrics or readings changed. Run again.",
      ),
    )
    return
  }
  let mut song = draft
  let changed : Map[Int32, Bool] = Map([])
  let weak = []
  for pair in d.pairs {
    if pair.chosen() is Some(c) {
      changed[pair.row] = true
      for unit in c.weak {
        weak.push((pair.row, unit))
      }
    }
  }
  for i, tail in d.tails {
    if !d.accepts[i] {
      continue
    }
    guard song.apply_tail(tail, locked=self.view.notes.locked) is Some(next) else {
      text(
        "liveStatus",
        l.pick(
          "尾音建议已过期，请重新扫描。", "語尾を再解析してください。",
          "Rescan stale release suggestions.",
        ),
      )
      return
    }
    song = next
  }
  if changed.is_empty() && !d.accepts.contains(true) {
    return
  }
  weak.append(self.review.weak.filter(p => !changed.contains(p.0)))
  let estimated = self.review.estimated.filter(i => !changed.contains(i))
  for pair in d.pairs {
    if pair.pick == "estimate" && changed.contains(pair.row) {
      estimated.push(pair.row)
    }
  }
  estimated.sort()
  let n = changed.length()
  let count = d.accepts.count_if(v => v)
  live_stop()
  tool_panel("liveDialog", false)
  self.replace({ ..self.view, song, unit: 0, }, evidence=weak, estimated~)
  d.reset_review()
  notify(
    l.pick(
      "已应用 \{n} 行打点和 \{count} 处尾音，可一次撤销。",
      "\{n} 行と語尾 \{count} 件を反映しました。一括で元に戻せます。",
      "Applied \{n} lines and \{count} releases. Undo restores the previous draft.",
    ),
  )
}

///|
fn Studio::live_fail(self : Studio, reason : String) -> Unit {
  let l = self.locale
  self.live.running = ""
  live_progress(0, 0)
  self.live_controls()
  text(
    "liveStatus",
    match reason {
      "model_hash" | "model_load" | "wrong_model" =>
        l.pick(
          "请选择本机的 nextfire-ja.onnx 歌声模型。", "歌唱モデル nextfire-ja.onnx を選択してください。",
          "Choose the local nextfire-ja.onnx singing model.",
        )
      "duration" =>
        l.pick(
          "音轨时长相差超过 150 ms，请用同一录音分离的人声。",
          "音源の長さが 150 ms 以上異なります。同じ録音から分離してください。",
          "Duration differs by over 150 ms. Use vocals from the same recording.",
        )
      "unsupported_wav" | "too_long" | "invalid_wav" =>
        l.pick(
          "请使用 8–96 kHz、128 MiB 以内的单声道或立体声 16 位 PCM WAV。",
          "128 MiB 以内の 8–96 kHz、16 bit PCM WAV（モノラル・ステレオ）を指定してください。",
          "Use an 8–96 kHz mono/stereo 16-bit PCM WAV up to 128 MiB.",
        )
      "empty" =>
        l.pick(
          "选区中没有可重算的歌词。检查锁定状态和已有打点选项。",
          "処理できる歌詞がありません。ロックと既存時刻の設定を確認してください。",
          "Nothing to align. Check locks and the option for existing timings.",
        )
      "cancel" =>
        l.pick(
          "已停止，项目未修改。", "中止しました。変更はありません。",
          "Stopped. No project changes.",
        )
      _ =>
        l.pick(
          "处理失败，原项目未修改。请检查音轨和可用内存。",
          "処理できませんでした。音源とメモリを確認してください。",
          "Processing failed. Check audio and memory. Project unchanged.",
        )
    },
  )
}

///|
fn Studio::live_cancel(self : Studio) -> Unit {
  self.live.generation += 1
  live_stop()
  live_cleanup()
  if self.live.running is ("dual" | "model" | "edition") {
    self.cancel_speech()
  }
  if !self.live.running.is_empty() {
    self.live_fail("cancel")
  }
}

///|
fn Studio::live_sources(self : Studio) -> Unit {
  let d = self.live
  if d.mix is None && self.raw_wav is Some(raw) {
    d.set_sources(raw, self.wav_name, None, "")
  }
  let key = self.live_key()
  if key != d.key {
    d.key = key
    d.reset_review()
  }
}

///|
fn Studio::live_load(self : Studio) -> Unit {
  guard self.live.running.is_empty() && self.live.mix is Some(mix) else {
    return
  }
  live_stop()
  live_file(
    fn(wav, name) {
      guard self.live.running.is_empty() &&
        @audio.parse_wave(wav) is Ok(pcm) &&
        pcm.rate >= 8000 &&
        pcm.rate <= 96000 else {
        self.live_fail("unsupported_wav")
        return
      }
      let ms = ((pcm.pcm.length() / pcm.stride).to_int64() *
      1000L /
      pcm.rate.to_int64()).to_int()
      guard (ms - self.duration).abs() <= 150 else {
        self.live_fail("duration")
        return
      }
      self.live.set_sources(mix, self.live.mix_name, Some(wav), name)
      text(
        "liveStatus",
        self.locale.pick(
          "请确认人声和原声的起点一致。", "冒頭の同期を確認してください。",
          "Check that the tracks start together.",
        ),
      )
      self.live_render(true)
    },
    fn() { self.live_fail("invalid_wav") },
  )
}

///|
fn Studio::live_prepare(self : Studio, dual : Bool) -> Unit {
  let d = self.live
  guard d.running.is_empty() && d.mix is Some(mix) else { return }
  if dual &&
    d.edition is Some(_) &&
    !session_confirm(
      self.locale.pick(
        "成功对齐后将替换未应用的跨版本结果，继续吗？", "同期後、未反映の照合結果を置き換えますか？",
        "Replace the unapplied version review after alignment?",
      ),
    ) {
    return
  }
  let source = d.stem.unwrap_or(mix)
  guard @audio.parse_wave(source) is Ok(w) &&
    w.rate >= 8000 &&
    w.rate <= 96000 &&
    source.length() <= 134217728 &&
    self.duration <= 1800000 else {
    self.live_fail("unsupported_wav")
    return
  }
  live_stop()
  live_cleanup()
  let strength = integer("liveStrength")
  if dual && strength == d.processed {
    self.live_run()
    return
  }
  guard self.live_draft() is Some(draft) else {
    self.live_fail("analysis")
    return
  }
  d.running = "scan"
  self.live_controls()
  live_progress(0, -1)
  text(
    "liveStatus",
    self.locale.pick(
      "正在分析人声与尾音…", "声と語尾を解析中…", "Analyzing vocals and releases…",
    ),
  )
  live_worker(
    source,
    draft.to_lrc(),
    @json.to_json(self.view.notes.locked).stringify(),
    strength,
    !dual,
    fn(audio, tail_json, event_json) {
      let tails : Array[@moonkara.TailSuggestion] = @json.from_json(
        @json.parse(tail_json),
      ) catch {
        _ => {
          self.live_fail("analysis")
          return
        }
      }
      let events : Array[@live.Event] = @json.from_json(@json.parse(event_json)) catch {
        _ => {
          self.live_fail("analysis")
          return
        }
      }
      d.dry = if audio.length() > 0 { Some(audio) } else { None }
      d.processed = strength
      d.running = ""
      live_progress(0, 0)
      if dual {
        self.live_run()
        return
      }
      d.events = events
      d.tails = tails
      d.accepts = Array::make(tails.length(), false)
      d.scanned = true
      d.tab = if tails.is_empty() { "events" } else { "tails" }
      text(
        "liveStatus",
        self.locale.pick(
          "扫描完成。尾音需勾选后才会应用。", "解析完了。必要な語尾のみ選択してください。",
          "Scan complete. Select releases to apply.",
        ),
      )
      self.live_render(true)
    },
    code => self.live_fail(code),
  )
}

///|
priv struct LiveJob {
  generation : Int32
  rows : Array[Int32]
  results : Array[Proposal]
  source : Bytes
  vocal : Bytes
}

///|
fn Studio::live_run(self : Studio) -> Unit {
  let d = self.live
  guard self.ready &&
    self.singing &&
    d.stem is Some(_) &&
    d.mix is Some(source) &&
    d.signal() is Some(vocal) else {
    self.live_fail("wrong_model")
    return
  }
  let rows = []
  let all = value("liveScope") == "all"
  for i in 0..<self.view.song.cues.length() {
    if !all && i != self.view.row {
      continue
    }
    if !self.view.notes.locked.contains(i) &&
      (checked("liveRedo") || self.can_retry(i)) {
      rows.push(i)
    }
  }
  if rows.is_empty() {
    self.live_fail("empty")
    return
  }
  let replaced = if all {
    d.pairs.length()
  } else {
    d.pairs.count_if(p => p.row == rows[0])
  }
  if (replaced > 0 || d.accepts.contains(true)) &&
    !session_confirm(
      self.locale.pick(
        "重跑将替换选区内的候选并清除尾音选择。其余行的候选仍会保留在本批中。继续吗？",
        "対象行の候補を置き換え、語尾の選択を解除します。他の行の候補は残ります。続けますか？",
        "Replace candidates in the selected range and clear release selections? Other rows will remain in this batch.",
      ),
    ) {
    return
  }
  d.running = "dual"
  self.live_controls()
  self.live_step(
    { rows, results: [], source, vocal, generation: d.generation, },
    0,
    None,
  )
}

///|
fn Studio::live_wave(self : Studio, data : Bytes) -> @audio.Envelope? {
  if self.raw_wav is Some(w) && same_recording(w, data) {
    self.wav
  } else {
    match @audio.decode_wav(data) {
      Ok(env) => Some(env)
      Err(_) => None
    }
  }
}

///|
fn Studio::live_refine(
  self : Studio,
  job : LiveJob,
  mix : Bool,
  vocal : @audio.Envelope?,
) -> @moonkara.Project {
  let mut draft = self.view.song
  let weak = []
  for p in job.results {
    let choice = if mix { p.a } else { p.b }
    if choice is Some(c) && draft.use_live(p.row, c) is Some(next) {
      draft = next
      for unit in c.weak {
        weak.push((p.row, unit))
      }
    }
  }
  if weak.is_empty() {
    return draft
  }
  let wave = if mix { self.live_wave(job.source) } else { vocal }
  draft.repair_phrases(weak, self.view.notes, wave).0
}

///|
/// Use exactly the same time window, model and dictionary on both inputs.
fn Studio::live_step(
  self : Studio,
  job : LiveJob,
  index : Int32,
  first : @moonkara.Candidate?,
) -> Unit {
  let d = self.live
  guard d.generation == job.generation &&
    d.running == "dual" &&
    panel_open("liveDialog") else {
    return
  }
  let l = self.locale
  let n = job.rows.length()
  if index >= 2 * n {
    d.running = ""
    let all = value("liveScope") == "all"
    let previous = d.pairs
    d.reset_review()
    // Apply the same timing cleanup as single-source alignment on each
    // track separately. Score raw model support, compare the final cuts.
    let vocal = if job.results.any(p => {
        (
          p.a is None &&
          p.b is None &&
          p.recovery is None &&
          self.view.song.cues[p.row].marks.is_empty()
        ) ||
        (p.b is Some(candidate) && !candidate.weak.is_empty())
      }) {
      self.live_wave(job.vocal)
    } else {
      None
    }
    let a = self.live_refine(job, true, vocal)
    let b = self.live_refine(job, false, vocal)
    d.pairs = job.results.map(p => {
      let left = p.a.map(c => @moonkara.Candidate::{ ..c, cue: a.cues[p.row], })
      let right = p.b.map(c => @moonkara.Candidate::{ ..c, cue: b.cues[p.row], })
      if left is None &&
        right is None &&
        p.recovery is None &&
        self.view.song.live_estimate(p.row, vocal) is Some(cue) {
        let candidate : @moonkara.Candidate = { cue, weak: [], score: 0, }
        {
          ..p,
          recovery: Some(candidate),
          recovery_kind: "estimate",
          pick: "estimate",
        }
      } else {
        { ..p, a: left, b: right, }
      }
    })
    // Re-aligning the current row must not discard choices on other rows.
    if !all && !previous.is_empty() {
      let replacement = d.pairs[0]
      d.pairs = previous.filter(p => p.row != replacement.row)
      d.pairs.push(replacement)
      d.pairs.sort_by((a, b) => a.row.compare(b.row))
    }
    d.skipped = if all || d.pairs.length() > 1 {
      self.view.song.cues.length() - d.pairs.length()
    } else {
      0
    }
    live_progress(0, 0)
    text(
      "liveStatus",
      l.pick(
        "逐句建议已生成。可试听、手选或保留原时间，再扫描尾音。",
        "行ごとの候補を確認し、語尾を再解析できます。", "Review the proposed timings, change a source or keep the original, then scan for releases.",
      ),
    )
    self.live_render(true)
    return
  }
  let row = job.rows[index / 2]
  let a = index % 2 == 0
  let cue = self.view.song.cues[row]
  let t = if a { "A" } else { "B" }
  let info = l.pick(
    "双路对齐", "2音源を同期中", "Aligning both sources",
  )
  text(
    "liveStatus",
    "\{info} · \{index/2+1} / \{n} · \{t} · \{clock(cue.start_ms)}",
  )
  live_progress(index, 2 * n)
  let accept = fn(candidate : @moonkara.Candidate?) {
    if a {
      self.live_step(job, index + 1, candidate)
    } else {
      let decision = @moonkara.compare_live(first, candidate)
      let complete = fn(recovery : @moonkara.Candidate?) {
        let recovery_kind = if recovery is Some(_) { "context" } else { "" }
        let pick = if recovery is Some(_) {
          recovery_kind
        } else {
          decision.choice
        }
        job.results.push({
          row,
          a: first,
          b: candidate,
          recovery,
          recovery_kind,
          pick,
        })
        self.live_step(job, index + 1, None)
      }
      // A single extra mix pass can recover a weak phrase whose first or
      // last consonant fell outside its individual recognition window.
      guard first is None &&
        candidate is None &&
        self.view.song.live_context(
          row,
          self.duration,
          self.dictionary,
          notes=self.view.notes,
        )
        is Some(plan) &&
        plan.next_window() is Some(w) &&
        @audio.samples16k(job.source, w.start_ms, w.end_ms) is Some(context) else {
        complete(None)
        return
      }
      text(
        "liveStatus",
        l.pick(
          "结合相邻行重试", "前後の行と再同期", "Retrying with neighbouring lines",
        ) +
        " · \{row+1} · \{clock(cue.start_ms)}",
      )
      infer(context, fn(logits) {
        if d.generation != job.generation ||
          d.running != "dual" ||
          !panel_open("liveDialog") {
          return
        }
        if logits.is_empty() {
          self.cancel_speech()
          self.live_fail("inference")
        } else if plan.push_window(Some(logits)) is Ok(_) {
          complete(plan.recover_live(row))
        } else {
          complete(None)
        }
      })
    }
  }
  guard self.view.song.window_end(row) is Some(stop) &&
    @audio.samples16k(
      if a {
        job.source
      } else {
        job.vocal
      },
      cue.start_ms,
      stop,
    )
    is Some(samples) else {
    frame(fn() { accept(None) })
    return
  }
  let count = samples.length()
  infer(samples, fn(logits) {
    if logits.is_empty() {
      self.cancel_speech()
      self.live_fail("inference")
      return
    }
    match
      self.view.song.live_candidate(
        row,
        count,
        logits,
        self.dictionary,
        pins=self.view.notes.on_line(row),
      ) {
      Ok(c) => accept(Some(c))
      Err(_) => accept(None)
    }
  })
}
