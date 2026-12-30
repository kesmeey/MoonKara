///|
fn Studio::plain_labels(self : Studio) -> Unit {
  let l = self.locale
  text("plainOpen", l.pick("纯文本", "テキスト", "Plain text"))
  title(
    "plainOpen",
    l.pick(
      "为没有时间轴的歌词生成时间", "時刻のない歌詞を同期",
      "Time lyrics without timestamps",
    ),
  )
  text("timedTab", l.pick("逐行 LRC", "行単位の LRC", "Line-timed LRC"))
  text(
    "plainTab",
    l.pick("纯文本歌词", "時刻なしの歌詞", "Plain text"),
  )
  text(
    "plainGuide",
    l.pick(
      "每行一句，重复的段落也要写全。按音量可快速估算，日语模型可识别发音。成功后将替换当前歌词，可撤销。",
      "一行ずつ繰り返しも含めて入力します。音量による推定と日本語モデルを選べます。成功時のみ歌詞が置き換わり、元に戻せます。",
      "Enter every line in order, including repeats. Draft from levels or use a Japanese model. Success replaces the current lyrics in one undoable edit.",
    ),
  )
  title(
    "plainInput",
    l.pick("无时间轴歌词", "時刻なしの歌詞", "Untimed lyrics"),
  )
  attr(
    "plainInput", "placeholder", "夜空に小さな星ひとつ\n踏切の音が遠くなる",
  )
  text(
    "plainDraft",
    l.pick("按音量估算", "音量で推定", "Draft from levels"),
  )
  text(
    "runPlain",
    l.pick("对齐整首歌", "曲全体を同期", "Align full song"),
  )
}

///|
priv enum AlignMode {
  TimedLines
  WholeSong
  Selection
}

///|
fn Studio::alignment_mode(self : Studio, mode : AlignMode) -> Unit {
  self.alignment = mode
  let plain = mode is WholeSong
  let timed = mode is TimedLines
  let section = mode is Selection
  attr("timedTab", "aria-pressed", timed.to_string())
  attr("plainTab", "aria-pressed", plain.to_string())
  attr("rangeTab", "aria-pressed", section.to_string())
  hide("rangePane", !section)
  hide("rangeRun", !section)
  hide("plainPane", !plain)
  hide("plainActions", !plain)
  hide("anchorActions", !timed)
  if section {
    self.init_range()
  }
  if plain {
    set_value("plainInput", self.plain)
  }
  self.speech_prompt()
}

///|
fn Studio::open_alignment(self : Studio, mode : AlignMode) -> Unit {
  media_cancel()
  self.pause()
  self.alignment_mode(mode)
  modal(true)
}

///|
fn Studio::plain_error(self : Studio, err : @moonkara.PlainError) -> Unit {
  self.busy = false
  self.speech_controls()
  text("speechStatus", self.locale.plain_error(err))
}

///|
fn Studio::apply_plain(
  self : Studio,
  result : Result[@moonkara.Project, @moonkara.PlainError],
  draft : Bool,
  evidence~ : Array[(Int32, Int32)] = [],
) -> Unit {
  match result {
    Err(reason) => self.plain_error(reason)
    Ok(song) => {
      self.busy = false
      let notes = self.match_notes()
      let (song, _) = song.repair_phrases(evidence, notes, self.part_levels())
      let n = song.cues.length()
      let pending = n - song.timed_count()
      let name = if self.mixer.current().part_audio is Some(_) {
        self.view.name
      } else if self.wav_name.is_empty() {
        "MoonKara"
      } else {
        self.wav_name
      }
      self.replace(
        { song, notes, name, row: 0, unit: 0, ms: song.cues[0].start_ms, },
        evidence~,
        estimated=if draft { Array::makei(n, i => i) } else { [] },
      )
      self.speech_controls()
      modal(false)
      let l = self.locale
      notify(
        if draft {
          l.pick(
            "已按音量估算 \{n} 行。请试听校准。",
            "音量から \{n} 行を推定しました。再生して確認してください。",
            "Drafted \{n} lines from levels. Review by ear.",
          )
        } else if pending > 0 {
          l.pick(
            "已对齐 \{n-pending} 行，\{pending} 行待打点。请在“复核”中查看。",
            "\{n-pending} 行を同期、未設定の \{pending} 行を確認してください。",
            "Aligned \{n-pending} lines. Review \{pending} untimed lines.",
          )
        } else {
          l.pick(
            "已对齐 \{n} 行。请试听校准。",
            "\{n} 行を同期しました。再生して確認してください。",
            "Aligned \{n} lines. Review by ear.",
          )
        },
      )
    }
  }
}

///|
/// Inference stays in the existing worker. Terminating the worker discards
/// this uncommitted plan along with its callback, including earlier chunks.
fn Studio::analyze_windows(
  self : Studio,
  data : Bytes,
  next_window : () -> @moonkara.PlainWindow?,
  push : (FixedArray[Float]?) -> Result[Unit, @moonkara.PlainError],
  until : Int32,
  finish : () -> Unit,
) -> Unit {
  guard self.part_wav() is Some(current) && same_recording(data, current) else {
    self.plain_error(InvalidFrames)
    return
  }
  while next_window() is Some(w) {
    let at = clock(w.end_ms)
    let total = clock(until)
    text(
      "speechStatus",
      self.locale.pick(
        "音频分析中", "音声を解析中", "Analyzing audio",
      ) +
      " · \{at} / \{total}",
    )
    guard @audio.samples16k(data, w.start_ms, w.end_ms) is Some(samples) else {
      if push(None) is Err(err) {
        self.plain_error(err)
        return
      }
      continue
    }
    infer(samples, fn(logits) {
      if logits.is_empty() {
        self.speech_error("inference")
      } else if push(Some(logits)) is Err(err) {
        self.plain_error(err)
      } else {
        self.analyze_windows(data, next_window, push, until, finish)
      }
    })
    return
  }
  finish()
}

///|
fn Studio::wire_plain(self : Studio) -> Unit {
  on("plainOpen", "click", fn() { self.open_alignment(WholeSong) })
  on("timedTab", "click", fn() { self.alignment_mode(TimedLines) })
  on("plainTab", "click", fn() { self.alignment_mode(WholeSong) })
  on("plainInput", "input", fn() {
    self.plain = value("plainInput")
    self.speech_prompt()
    self.autosave()
  })
  on("plainDraft", "click", fn() {
    guard self.part_levels() is Some(audio) && !self.busy else { return }
    self.apply_plain(@moonkara.draft_plain(self.plain, audio), true)
  })
  on("runPlain", "click", fn() {
    guard self.part_wav() is Some(data) && self.ready && !self.busy else {
      return
    }
    if !self.view.notes.locked.is_empty() {
      text(
        "speechStatus",
        self.locale.pick(
          "当前轨有锁定行，请使用局部重对齐。", "ロックした行があります。範囲同期をご利用ください。",
          "Use selection mode to keep locked timings.",
        ),
      )
      return
    }
    match
      @moonkara.plan_plain(
        self.plain,
        self.part_duration(),
        self.dictionary,
        notes=self.match_notes(),
        singing=self.singing,
      ) {
      Err(err) => self.plain_error(err)
      Ok(plan) => {
        self.busy = true
        self.speech_controls()
        self.analyze_windows(
          data,
          fn() { plan.next_window() },
          input => plan.push_window(input),
          self.part_duration(),
          fn() {
            let result = plan.finish()
            self.apply_plain(result, false, evidence=plan.weak_marks())
          },
        )
      }
    }
  })
}
