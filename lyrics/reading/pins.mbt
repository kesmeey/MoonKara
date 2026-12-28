///|
/// Offsets are UTF-16 code units, like a text selection in the editor.
#derive(ToJson, FromJson, Eq)
pub(all) struct Pin {
  row : Int32
  at : Int32
  word : String
  kana : String
}

///|
#derive(ToJson, FromJson, Eq)
pub(all) struct Notes {
  pins : Array[Pin]
  locked : Array[Int32]
}

///|
pub fn empty_notes() -> Notes {
  { pins: [], locked: [], }
}

///|
pub fn Notes::on_line(self : Notes, row : Int32) -> Array[Pin] {
  self.pins.filter(p => p.row == row)
}

///|
fn Pin::matches_word(self : Pin, line : String) -> Bool {
  self.at >= 0 &&
  self.at <= line.length() &&
  !self.word.is_empty() &&
  self.word.length() <= line.length() - self.at &&
  line[self.at:self.at + self.word.length()] == self.word[:] &&
  !self.word.iter().any(c => c.is_control())
}

///|
pub fn Pin::fits(self : Pin, line : String) -> Bool {
  self.matches_word(line) &&
  !self.kana.is_empty() &&
  self.kana.iter().all(is_kana) &&
  !self.kana.has_prefix("ー")
}

///|
/// Assign a single reading, replacing any intersecting selections.
pub fn Notes::edit(
  self : Notes,
  row : Int32,
  line : String,
  at : Int32,
  word : String,
  kana : String,
) -> Notes? {
  let pin : Pin = { row, at, word, kana: hiragana(kana), }
  guard row >= 0 &&
    (if kana.is_empty() { pin.matches_word(line) } else { pin.fits(line) }) else {
    return None
  }
  let pins = self.pins.filter(p => {
    p.row != row || p.at >= at + word.length() || p.at + p.word.length() <= at
  })
  if !kana.is_empty() {
    pins.push(pin)
    pins.sort_by((a, b) => {
      if a.row == b.row {
        a.at.compare(b.at)
      } else {
        a.row.compare(b.row)
      }
    })
  }
  Some({ ..self, pins, })
}

///|
/// Split before lexical lookup, so a longer dictionary entry cannot consume
/// a character explicitly selected by the editor.
pub fn analyze(
  text : String,
  dictionary : Map[String, String],
  pins~ : Array[Pin] = [],
) -> Array[Segment] {
  if pins.is_empty() {
    return scan_words(text, dictionary)
  }
  let out = []
  let mut cursor = 0
  for p in pins {
    if p.at < cursor || !p.fits(text) {
      continue
    }
    if cursor < p.at {
      out.append(scan_words(text[cursor:p.at].to_owned(), dictionary))
    }
    out.push({ text: p.word, kana: hiragana(p.kana), unknown: false, })
    cursor = p.at + p.word.length()
  }
  if cursor < text.length() {
    out.append(scan_words(text[cursor:].to_owned(), dictionary))
  }
  out
}
