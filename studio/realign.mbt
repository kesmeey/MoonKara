///|
fn Studio::range_labels(self : Studio) -> Unit {
  let l = self.locale
  text(
    "rangeOpen",
    l.pick("局部重对齐", "範囲を再同期", "Realign selection"),
  )
  text("rangeTab", l.pick("局部", "範囲", "Selection"))
  text(
    "rangeGuide",
    l.pick(
      "选区内已锁定的行保持不变。请包含完整演唱片段，确认后可一次撤销。",
      "ロックされた行は変更しません。歌声全体を含めてください。一度で元に戻せます。",
      "Include each phrase in full. Locked lines stay unchanged. Undo restores the selection.",
    ),
  )
  text("firstLabel", l.pick("起始行", "開始行", "First line"))
  text("lastLabel", l.pick("结束行", "終了行", "Last line"))
  text("fromLabel", l.pick("开始 (ms)", "開始 (ms)", "Start (ms)"))
  text("untilLabel", l.pick("结束 (ms)", "終了 (ms)", "End (ms)"))
  text(
    "rangeReset",
    l.pick("恢复建议", "推奨値に戻す", "Reset range"),
  )
  text(
    "rangeRun",
    l.pick("重新对齐选区", "範囲を再同期", "Realign selection"),
  )
}

///|
fn Studio::range_reason(self : Studio, code : String) -> String {
  let l = self.locale
  match code {
    "locked" =>
      l.pick(
        "选区包含锁定行，请缩小选区或解锁。", "ロックされた行を除外するか解除してください。",
        "Exclude locked lines or unlock them first.",
      )
    "invalid_rows" =>
      l.pick(
        "请按顺序填写有效行号。", "行番号を順番に指定してください。",
        "Enter a valid first and last line in order.",
      )
    "simultaneous" =>
      l.pick(
        "选区含同时开唱的歌词，请手动校准。", "同時に始まる行は手動で調整してください。",
        "Simultaneous lines require manual timing.",
      )
    "no_room" =>
      l.pick(
        "相邻行间没有足够的音频。请扩大选区。", "前後の行の間に余裕がありません。対象の行を増やしてください。",
        "No room between neighboring lines. Include more lines.",
      )
    "invalid_window" =>
      l.pick(
        "请在允许范围内至少选择 25 毫秒。", "範囲内で 25 ミリ秒以上を選択してください。",
        "Choose at least 25 ms inside the allowed range.",
      )
    _ =>
      l.pick(
        "无法保留原文，本次未做修改。", "原文を保持できないため変更していません。",
        "Could not preserve the lyrics. Nothing changed.",
      )
  }
}

///|
fn Studio::init_range(self : Studio) -> Unit {
  let count = self.view.song.cues.length().to_string()
  for id in ["rangeFirst", "rangeLast"] {
    attr(id, "max", count)
    set_value(id, (self.view.row + 1).to_string())
  }
  self.range_controls(reset=true)
}

///|
fn Studio::range_controls(self : Studio, reset~ : Bool = false) -> Unit {
  let active = self.alignment is Selection
  disable("rangeRun", true)
  if !active {
    return
  }
  for id in ["rangeFirst", "rangeLast", "rangeReset", "rangeFrom", "rangeUntil"] {
    disable(id, self.busy || self.part_levels() is None)
  }
  let l = self.locale
  let song = self.view.song
  let first = integer("rangeFirst").max(0) - 1
  let last = integer("rangeLast").max(0) - 1
  let count = song.cues.length()
  text(
    "rangeSample",
    if first >= 0 && last >= first && last < count {
      let tail = if first == last {
        ""
      } else {
        "  …  " + song.cues[last].text
      }
      let rows = if first == last {
        (first + 1).to_string()
      } else {
        "\{first+1}–\{last+1}"
      }
      "\{rows} / \{count}　" + song.cues[first].text + tail
    } else {
      ""
    },
  )
  let candidate = song.realign_bounds(first, last, self.part_duration())
  guard self.part_levels() is Some(_) && candidate is Ok(b) else {
    text(
      "rangeBounds",
      match candidate {
        Err(code) if self.part_levels() is Some(_) => self.range_reason(code)
        _ =>
          l.pick(
            "请先载入音频。", "音源を開いてください。", "Load audio first.",
          )
      },
    )
    for id in ["rangeFrom", "rangeUntil"] {
      set_value(id, "")
      disable(id, true)
    }
    disable("rangeReset", true)
    return
  }
  if reset {
    set_value("rangeFrom", b.start_ms.to_string())
    set_value("rangeUntil", b.end_ms.to_string())
  }
  for id in ["rangeFrom", "rangeUntil"] {
    attr(id, "min", b.min_ms.to_string())
    attr(id, "max", b.max_ms.to_string())
  }
  let start = integer("rangeFrom")
  let end = integer("rangeUntil")
  let allowed = start >= b.min_ms &&
    end <= b.max_ms &&
    end > start &&
    end - start >= 25
  let extra = if allowed {
    ""
  } else {
    "\n" + self.range_reason("invalid_window")
  }
  text(
    "rangeBounds",
    l.pick("可用范围", "指定可能", "Allowed") +
    "  \{b.min_ms} – \{b.max_ms} ms" +
    extra,
  )
  disable("rangeRun", !allowed || !self.ready || self.busy)
}

///|
fn Studio::range_error(self : Studio, err : @moonkara.RealignError) -> Unit {
  self.busy = false
  self.speech_controls()
  text(
    "speechStatus",
    match err {
      Range(code) => self.range_reason(code)
      Alignment(reason) => self.locale.plain_error(reason)
    },
  )
}

///|
fn Studio::start_range(self : Studio) -> Unit {
  guard self.part_wav() is Some(data) &&
    self.ready &&
    !self.busy &&
    self.alignment is Selection else {
    return
  }
  let first = integer("rangeFirst").max(0) - 1
  let last = integer("rangeLast").max(0) - 1
  let start = integer("rangeFrom")
  let end = integer("rangeUntil")
  let plan = match
    self.view.song.plan_blocks(
      first,
      last,
      start,
      end,
      self.part_duration(),
      self.dictionary,
      notes=self.view.notes,
      singing=self.singing,
    ) {
    Err(err) => {
      self.range_error(err)
      return
    }
    Ok(job) => job
  }
  self.busy = true
  self.speech_controls()
  self.analyze_windows(
    data,
    fn() { plan.next_window() },
    input => plan.push_window(input),
    end,
    fn() {
      match plan.finish() {
        Err(err) => self.range_error(err)
        Ok(song) => {
          let evidence = self.review.weak.filter(p => {
            p.0 < first || p.0 > last || self.view.notes.locked.contains(p.0)
          })
          for p in plan.weak_marks() {
            evidence.push(p)
          }
          let (song, _) = song.repair_phrases(
            evidence,
            self.view.notes,
            self.part_levels(),
            first~,
            last~,
          )
          self.busy = false
          self.replace(
            {
              ..self.view,
              song,
              row: first,
              unit: 0,
              ms: song.cues[first].marks[0].start_ms,
            },
            evidence~,
          )
          self.speech_controls()
          modal(false)
          notify(
            if first == last {
              self.locale.pick(
                "已重新对齐第 \{first+1} 行。",
                "\{first+1} 行目を再同期しました。",
                "Realigned line \{first+1}.",
              )
            } else {
              self.locale.pick(
                "已重新对齐第 \{first+1}–\{last+1} 行。其余行保持原样。",
                "\{first+1}～\{last+1} 行目を再同期しました。ほかの行は変更していません。",
                "Realigned lines \{first+1}–\{last+1}. Other lines are unchanged.",
              )
            },
          )
        }
      }
    },
  )
}

///|
fn Studio::wire_range(self : Studio) -> Unit {
  on("rangeOpen", "click", fn() { self.open_alignment(Selection) })
  on("rangeTab", "click", fn() { self.alignment_mode(Selection) })
  on("rangeReset", "click", fn() { self.range_controls(reset=true) })
  for id in ["rangeFirst", "rangeLast"] {
    on(id, "input", fn() { self.range_controls(reset=true) })
  }
  for id in ["rangeFrom", "rangeUntil"] {
    on(id, "input", fn() { self.range_controls() })
  }
  on("rangeRun", "click", fn() { self.start_range() })
}
