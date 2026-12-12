///|
/// The surface form is always exact. Unresolved kanji have no reading
/// and set unknown. Other scripts and punctuation are left unannotated.
pub(all) struct Segment {
  text : String
  kana : String
  unknown : Bool
}

///|
/// Read surface<TAB>kana. Blank rows and whole-line # comments are ignored.
/// On malformed data or a duplicate word, report its one-based source row.
pub fn dictionary(tsv : String) -> Result[Map[String, String], Int32] {
  let words : Map[String, String] = Map([])
  let padding = " \t\r\n　"
  for i, raw in tsv.split("\n") {
    let line = if i == 0 { raw.trim_start(chars="\u{FEFF}") } else { raw }
    let trimmed = line.trim(chars=padding)
    if trimmed.is_empty() || trimmed.has_prefix("#") {
      continue
    }
    guard line.split_once("\t") is Some((word, value)) &&
      !value.contains_char('\t') else {
      return Err(i + 1)
    }
    let key = word.trim(chars=padding).to_owned()
    let kana = hiragana(value.trim(chars=padding).to_owned())
    guard !key.is_empty() &&
      !key.iter().any(c => c.is_control()) &&
      !words.contains(key) &&
      !kana.is_empty() &&
      kana.iter().all(is_kana) &&
      !kana.has_prefix("ー") else {
      return Err(i + 1)
    }
    words[key] = kana
  }
  Ok(words)
}

///|
fn is_han(c : Char) -> Bool {
  c
  is ('々'
  | '〇'
  | '〆'
  | '\u3400'..<='\u4DBF'
  | '\u4E00'..<='\u9FFF'
  | '\uF900'..<='\uFAFF'
  | '\u{20000}'..<='\u{2EE5F}'
  | '\u{2F800}'..<='\u{2FA1F}'
  | '\u{30000}'..<='\u{3347F}')
}

///|
/// Only probe lengths that occur after this initial character. A single
/// long custom phrase should not slow down every other position in a song.
fn word_widths(words : Map[String, String]) -> Map[Char, Array[Int32]] {
  let table : Map[Char, Array[Int32]] = Map([])
  for word in words.keys() {
    if word.get_char(0) is Some(c) {
      let lengths = table.get_or_init(c, fn() { [] })
      let n = word.char_length()
      if !lengths.contains(n) {
        lengths.push(n)
      }
    }
  }
  for lengths in table.values() {
    lengths.sort_by((a, b) => b.compare(a))
  }
  table
}

///|
fn lookup(
  chars : Array[Char],
  start : Int32,
  words : Map[String, String],
  widths : Map[Char, Array[Int32]],
) -> (String, Int32)? {
  guard widths.get(chars[start]) is Some(lengths) else { return None }
  for n in lengths {
    if n > chars.length() - start {
      continue
    }
    let end = start + n
    let surface = String::from_array(chars[start:end])
    if words.get(surface) is Some(kana) && !kana.is_empty() {
      return Some((kana, end))
    }
  }
  None
}

///|
/// Longest custom word first, then the longest matching lexical entry.
/// Hand-curated readings win ties. Unmatched kana follow mora boundaries.
pub fn analyze(
  text : String,
  dictionary : Map[String, String],
) -> Array[Segment] {
  let chars = text.to_array()
  let widths = word_widths(dictionary)
  let result = []
  let mut i = 0
  let mut passthrough = 0
  while i < chars.length() {
    let c = chars[i]
    let recognized = match lookup(chars, i, dictionary, widths) {
      Some((kana, end)) => Some((hiragana(kana), end))
      None if is_han(c) =>
        lookup_extended(chars, i, lookup(chars, i, common, common_widths))
      None => None
    }
    let (kana, end, unknown) = match recognized {
      Some((reading, stop)) => (reading, stop, false)
      None if is_han(c) => ("", i + 1, true)
      None if is_kana(c) => {
        let (reading, stop) = mora(chars, i)
        (reading, stop, false)
      }
      None => {
        i += 1
        continue
      }
    }
    if i > passthrough {
      result.push({
        text: String::from_array(chars[passthrough:i]),
        kana: "",
        unknown: false,
      })
    }
    result.push({ text: String::from_array(chars[i:end]), kana, unknown, })
    i = end
    passthrough = end
  }
  if passthrough < chars.length() {
    result.push({
      text: String::from_array(chars[passthrough:]),
      kana: "",
      unknown: false,
    })
  }
  result
}
