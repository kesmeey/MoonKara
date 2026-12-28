///|
fn Studio::match_notes(self : Studio) -> @reading.Notes {
  let rows = self.plain
    .split("\n")
    .map(x => x.trim(chars=" \t\r　\u{FEFF}").to_owned())
    .filter(s => !s.is_empty())
    .to_array()
  let v = self.view
  if rows == v.song.cues.map(c => c.text) {
    v.notes
  } else {
    @reading.empty_notes()
  }
}

///|
fn Studio::line_tool_labels(self : Studio) -> Unit {
  let l = self.locale
  let v = self.view
  let fixed = v.notes.locked.contains(v.row)
  text(
    "lineTools",
    (if fixed { "◆ " } else { "" }) +
    l.pick("改音与锁定", "読み・固定", "Reading & lock"),
  )
  text(
    "lineHeading",
    l.pick(
      "本行读音与时间", "行の読みと時刻", "Line readings and timing",
    ),
  )
  title("lineClose", l.pick("关闭", "閉じる", "Close"))
  title("pinKana", l.pick("假名读音", "読み仮名", "Kana reading"))
  text(
    "lineHelp",
    l.pick(
      "在歌词中拖选要改音的字词，输入假名。改全文会更新本轨词典，逐处指定的读音优先。",
      "歌詞の一部を選んで読みを入力。個別の読みは辞書より優先されます。",
      "Select text and enter kana. Local readings take priority over the track dictionary.",
    ),
  )
  text("pinApply", l.pick("只改此处", "ここだけ", "This occurrence"))
  text("pinAll", l.pick("改全文同词", "トラック全体", "Whole track"))
  text(
    "pinRemove",
    l.pick("清除局部读音", "個別指定を解除", "Clear override"),
  )
  text(
    "lockHelp",
    l.pick(
      "锁定行保留原时间，重对齐时分段跳过。重复句可借用相同分词的节奏，保留本行首尾。",
      "固定行は再同期でスキップします。同じ歌詞のリズムを行の長さに合わせて適用できます。",
      "Locked timings stay in place during realignment. Reuse the rhythm of matching lines without changing this line’s endpoints.",
    ),
  )
  text(
    "lockRow",
    if fixed {
      l.pick("解除锁定", "固定を解除", "Unlock timing")
    } else {
      l.pick("锁定本行时间", "時刻を固定", "Lock timing")
    },
  )
  text(
    "useRepeat",
    l.pick(
      "借用重复句节奏", "繰り返しのリズムを適用", "Use repeat rhythm",
    ),
  )
  disable("lockRow", v.song.cues[v.row].marks.is_empty())
  disable("useRepeat", fixed || v.song.cues[v.row].marks.length() < 2)
}

///|
extern "js" fn line_selection(start : Int32, end : Int32) -> Unit =
  #| (a,b) => document.getElementById("linePhrase").setSelectionRange(a,b)

///|
extern "js" fn selection_edge(end : Bool) -> Int32 =
  #| end => { const el=document.getElementById("linePhrase"); return end ? el.selectionEnd : el.selectionStart; }

///|
extern "js" fn new_selection(force : Bool) -> Bool =
  #| force => {const field=document.getElementById("linePhrase"), key=field.selectionStart+"-"+field.selectionEnd;
  #| if(!force && key===field.lastSelection) return false;
  #| field.lastSelection=key; return true;}

///|
fn Studio::selection_changed(self : Studio, force~ : Bool = false) -> Unit {
  guard new_selection(force) else { return }
  let v = self.view
  let line = v.song.cues[v.row].text
  let a = selection_edge(false)
  let b = selection_edge(true)
  let word = if a < b && b <= line.length() { line[a:b].to_owned() } else { "" }
  text("pinWord", word)
  for id in ["pinApply", "pinAll", "pinRemove"] {
    disable(id, word.trim().is_empty())
  }
  let mut kana = ""
  for p in @reading.analyze(line, self.dictionary, pins=v.notes.on_line(v.row)) {
    if p.text == word {
      kana = p.kana
      break
    }
  }
  for pin in v.notes.on_line(v.row) {
    if pin.at == a && pin.word == word {
      kana = pin.kana
    }
  }
  set_value("pinKana", kana)
}

///|
fn Studio::save_pin(self : Studio, mode : String) -> Unit {
  let v = self.view
  let a = selection_edge(false)
  let b = selection_edge(true)
  let line = v.song.cues[v.row].text
  guard a < b && b <= line.length() else { return }
  let word = line[a:b].to_owned()
  let kana = if mode == "pinRemove" {
    ""
  } else {
    value("pinKana").trim().to_owned()
  }
  let specific = mode == "pinApply"
  guard (mode == "pinRemove" || !kana.is_empty()) &&
    v.notes.edit(v.row, line, a, word, if specific { kana } else { "" })
    is Some(notes) &&
    (mode == "pinRemove" || @reading.dictionary(word + "\t" + kana) is Ok(_)) else {
    text(
      "lineResult",
      self.locale.pick(
        "请选择原词并输入有效的假名。", "正しい読み仮名を入力してください。",
        "Select text and enter valid kana.",
      ),
    )
    return
  }
  let before = self.dictionary_text
  if mode == "pinAll" {
    let lines = self.dictionary_text
      .split("\n")
      .filter(x => !x.trim(chars=" \t\r　\u{FEFF}").has_prefix(word + "\t"))
      .map(x => x.to_owned())
      .to_array()
    lines.push(word + "\t" + kana)
    let tsv = lines.join("\n").trim_start(chars="\n").to_owned()
    guard @reading.dictionary(tsv) is Ok(words) && words.contains(word) else {
      text("lineResult", self.locale.bad_dictionary(1))
      return
    }
    self.dictionary = words
    self.dictionary_text = tsv
    self.review.invalidate()
    tool_panel("linePanel", false)
    self.replace({ ..v, notes, }, word_change=(before, tsv), evidence=[])
    return
  }
  tool_panel("linePanel", false)
  self.replace(
    { ..v, notes, },
    evidence=self.review.weak.filter(p => p.0 != v.row),
  )
}

///|
fn Studio::wire_line_tools(self : Studio) -> Unit {
  on("lineTools", "click", fn() {
    self.pause()
    let v = self.view
    let c = v.song.cues[v.row]
    set_value("linePhrase", c.text)
    text("lineResult", "")
    let mut a = 0
    for i in 0..<v.unit {
      a += c.marks[i].text.length()
    }
    let width = if c.marks.get(v.unit) is Some(m) {
      m.text.trim_end(chars=" 　").length()
    } else {
      c.text.length()
    }
    let out = StringBuilder()
    for i, p in v.notes.on_line(v.row) {
      out.write_string(
        "<button data-i=\"\{i}\">\{escape_text(p.word)} · \{escape_text(p.kana)}</button>",
      )
    }
    markup("pinList", out.to_string())
    tool_panel("linePanel", true)
    line_selection(a, a + width)
    self.selection_changed(force=true)
  })
  on("linePhrase", "select", fn() { self.selection_changed() })
  on_index("pinList", i => {
    if self.view.notes.on_line(self.view.row).get(i) is Some(pin) {
      line_selection(pin.at, pin.at + pin.word.length())
      self.selection_changed()
    }
  })
  on("lineClose", "click", fn() { tool_panel("linePanel", false) })
  for id in ["pinApply", "pinAll", "pinRemove"] {
    on(id, "click", fn() { self.save_pin(id) })
  }
  on("lockRow", "click", fn() {
    let v = self.view
    let locked = v.notes.locked.filter(i => i != v.row)
    if locked.length() == v.notes.locked.length() {
      locked.push(v.row)
      locked.sort()
    }
    tool_panel("linePanel", false)
    self.replace({ ..v, notes: { ..v.notes, locked, }, })
  })
  on("useRepeat", "click", fn() {
    let v = self.view
    let weak = Array::makei(v.song.cues[v.row].marks.length(), i => (v.row, i))
    let (song, n) = v.song.repair_phrases(weak, v.notes, self.wav, force=true)
    guard n > 0 else {
      text(
        "lineResult",
        self.locale.pick(
          "没有可安全套用的新节奏。请检查歌词、读音、时长和停顿。",
          "適用できる別のリズムがありません。", "No compatible rhythm change. Check words, readings, tempo and rests.",
        ),
      )
      return
    }
    tool_panel("linePanel", false)
    self.replace({ ..v, song, })
  })
}
