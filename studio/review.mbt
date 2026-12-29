///|
priv struct HistoryEntry {
  estimated : Array[Int32]
  word_change : (String, String)?
  view : Snapshot
  weak : Array[(Int32, Int32)]
  epoch : Int32
}

///|
priv struct ReviewState {
  mut estimated : Array[Int32]
  mut epoch : Int32
  mut weak : Array[(Int32, Int32)]
  mut issues : Array[@moonkara.ReviewIssue]
  by_line : Map[Int32, Bool]
  by_unit : Map[(Int32, Int32), Array[@moonkara.ReviewIssue]]
}

///|
fn review_state(
  evidence~ : @workspace.Evidence = @workspace.no_evidence(),
) -> ReviewState {
  {
    estimated: evidence.estimated,
    epoch: 0,
    weak: evidence.weak,
    issues: [],
    by_line: {},
    by_unit: {},
  }
}

///|
/// A change of readings invalidates every old model result,
/// including any results attached to snapshots still in the undo stack.
fn ReviewState::invalidate(self : ReviewState) -> Unit {
  self.epoch += 1
  self.weak = []
}

///|
/// A manual edit invalidates the affected units only. Neither an imported
/// timestamp nor a volume threshold can recreate acoustic evidence.
fn Studio::retained_evidence(
  self : Studio,
  song : @moonkara.Project,
) -> Array[(Int32, Int32)] {
  self.review.weak.filter(key => {
    let (i, j) = key
    guard self.view.song.cues.get(i) is Some(a) &&
      song.cues.get(i) is Some(b) &&
      a.marks.get(j) is Some(x) &&
      b.marks.get(j) is Some(y) else {
      return false
    }
    a.text == b.text &&
    x.text == y.text &&
    x.start_ms == y.start_ms &&
    a.unit_end(j) == b.unit_end(j)
  })
}

///|
fn Studio::refresh_review(self : Studio) -> Unit {
  let r = self.review
  let song = self.view.song
  r.by_line.clear()
  r.by_unit.clear()
  let issues = song.review(self.wav)
  for row in r.estimated {
    if song.cues.get(row) is Some(cue) && cue.marks.get(0) is Some(m) {
      issues.push({
        row,
        unit: 0,
        code: "estimated",
        at_ms: m.start_ms,
        duration_ms: cue.end_ms - m.start_ms,
      })
    }
  }
  for key in r.weak {
    let (row, unit) = key
    guard song.cues.get(row) is Some(cue) && cue.marks.get(unit) is Some(m) else {
      continue
    }
    let at_ms = m.start_ms
    issues.push({
      row,
      unit,
      code: "weak_ctc",
      at_ms,
      duration_ms: cue.unit_end(unit) - at_ms,
    })
  }
  issues.sort_by((a, b) => {
    if a.row != b.row {
      a.row.compare(b.row)
    } else {
      a.unit.compare(b.unit)
    }
  })
  for issue in issues {
    r.by_line[issue.row] = true
    r.by_unit.get_or_init((issue.row, issue.unit), fn() { [] }).push(issue)
  }
  r.issues = issues
}

///|
extern "js" fn review_modal(open : Bool) -> Unit =
  #| open => { const d = document.getElementById("reviewDialog"); open ? d.showModal() : d.close(); }

///|
fn Studio::review_labels(self : Studio) -> Unit {
  let l = self.locale
  let n = self.review.issues.length()
  text("reviewLabel", l.pick("复核", "確認", "Review"))
  text("reviewCount", n.to_string())
  hide("reviewCount", n == 0)
  text(
    "reviewTitle",
    l.pick("时间轴复核", "タイミングの確認", "Review timing"),
  )
  title("reviewClose", l.pick("关闭", "閉じる", "Close"))
  text("reviewNext", l.pick("下一处 →", "次へ →", "Next →"))
  title(
    "reviewFilter",
    l.pick("按原因筛选", "原因で絞り込む", "Filter by reason"),
  )
  text("reviewAll", l.pick("全部提示", "すべて", "All findings"))
  text("reviewTiming", l.pick("时间边界", "時間の境界", "Timing"))
  text("reviewQuiet", l.pick("静音片段", "無音区間", "Quiet regions"))
  text(
    "reviewEvidence",
    l.pick(
      "声学证据不足", "音声根拠が弱い箇所", "Weak model evidence",
    ),
  )
  text(
    "reviewPending",
    l.pick("待打点或估算", "未設定・推定", "Untimed / estimated"),
  )
  text(
    "reviewGuide",
    if self.wav is None {
      l.pick(
        "选择一项定位到歌词。载入音频还能检查静音和越界。",
        "項目を選ぶと歌詞に移動します。音源を開くと無音や範囲外も確認できます。",
        "Select a finding to jump to it. Load audio to check silence and boundaries.",
      )
    } else {
      l.pick(
        "点选提示可定位复听。声学和估算标记来自上次打轴，换音源后可重试。",
        "項目を選択して試聴できます。前回の同期・推定の記録は別音源でも確認できます。",
        "Select a finding to listen. Saved alignment flags and estimates refer to the last timing pass, even after changing audio.",
      )
    },
  )
}

///|
fn category(code : String) -> String {
  match code {
    "weak_ctc" => "ctc"
    "untimed" | "estimated" => "pending"
    "silent" | "silent_tail" | "late_start" => "audio"
    _ => "timing"
  }
}

///|
fn reason(l : @ui.Locale, issue : @moonkara.ReviewIssue) -> String {
  let ms = issue.duration_ms.to_string() + " ms"
  match issue.code {
    "estimated" =>
      l.pick(
        "按音量估算，请复听", "音量から推定・要確認", "Level estimate · check by ear",
      )
    "untimed" =>
      l.pick(
        "尚未标注逐字时间", "単語の時刻なし", "No word timing",
      )
    "weak_ctc" =>
      l.pick(
        "上次对齐证据较弱，建议复听", "前回の音声の根拠が弱いため要確認",
        "Weak evidence in the last alignment",
      )
    "short" =>
      l.pick("单元过短", "短い区間", "Short unit") + " · " + ms
    "overlap" =>
      l.pick(
        "与前行重叠", "前の行と重複", "Overlaps an earlier line",
      ) +
      " · " +
      ms
    "outside" =>
      l.pick(
        "超出音频范围", "音源の範囲外", "Outside the recording",
      )
    "silent" =>
      l.pick(
        "单元内接近静音", "無音に近い区間", "Nearly silent unit",
      ) +
      " · " +
      ms
    "late_start" =>
      l.pick("起点后有静音", "開始後に無音", "Quiet after onset") +
      " · " +
      ms
    _ =>
      l.pick("行尾静音", "行末に無音", "Trailing silence") +
      " · " +
      ms
  }
}

///|
fn Studio::review_list(self : Studio) -> Unit {
  let l = self.locale
  let filter = value("reviewFilter")
  let out = StringBuilder()
  let mut visible = 0
  for i, item in self.review.issues {
    if filter != "all" && category(item.code) != filter {
      continue
    }
    let cue = self.view.song.cues[item.row]
    let excerpt = match cue.marks.get(item.unit) {
      Some(m) => m.text
      None => cue.text
    }
    visible += 1
    out.write_string(
      "<button data-i=\"\{i}\"><span class=\"revAt\">\{item.row+1} · \{clock(item.at_ms)}</span><span class=\"revWord\">\{escape_text(excerpt)}</span><span class=\"revWhy\">\{reason(l,item)}</span></button>",
    )
  }
  text(
    "reviewSummary",
    l.pick(
      "\{visible} 条提示",
      "\{visible} 件",
      if visible == 1 {
        "1 finding"
      } else {
        "\{visible} findings"
      },
    ),
  )
  if visible == 0 {
    out.write_string(
      "<p>" +
      l.pick(
        "当前没有匹配的提示。", "該当する項目はありません。",
        "No matching findings.",
      ) +
      "</p>",
    )
  }
  markup("reviewList", out.to_string())
}

///|
fn Studio::review_note(self : Studio) -> Unit {
  let v = self.view
  guard self.review.by_unit.get((v.row, v.unit)) is Some(items) else {
    hide("reviewNote", true)
    return
  }
  text(
    "reviewText",
    items.map(item => reason(self.locale, item)).join("  ·  "),
  )
  hide("reviewNext", self.review.by_unit.length() < 2)
  hide("reviewNote", false)
}

///|
fn Studio::visit_finding(self : Studio, issue : @moonkara.ReviewIssue) -> Unit {
  self.pause()
  self.view = {
    ..self.view,
    row: issue.row,
    unit: issue.unit,
    ms: issue.at_ms.min(self.duration),
  }
  self.editor()
  self.position(issue.at_ms, follow=false)
  self.autosave()
}

///|
fn Studio::wire_review(self : Studio) -> Unit {
  on("reviewOpen", "click", fn() {
    self.pause()
    set_value("reviewFilter", "all")
    self.review_list()
    review_modal(true)
  })
  on("reviewClose", "click", fn() { review_modal(false) })
  on("reviewFilter", "change", fn() { self.review_list() })
  on_index("reviewList", fn(i) {
    review_modal(false)
    if self.review.issues.get(i) is Some(item) {
      self.visit_finding(item)
    }
  })
  on("reviewNext", "click", fn() {
    let v = self.view
    for issue in self.review.issues {
      if issue.row > v.row || (issue.row == v.row && issue.unit > v.unit) {
        self.visit_finding(issue)
        return
      }
    }
    if self.review.issues.get(0) is Some(item) {
      self.visit_finding(item)
    }
  })
}
