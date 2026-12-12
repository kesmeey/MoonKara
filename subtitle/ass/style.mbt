///|
pub(all) enum Guide {
  Off
  Hiragana
  Katakana
  Romaji
}

///|
pub struct Style {
  base : String
  accent : String
  size : Int32
  guide : Guide
}

///|
pub fn defaults(guide~ : Guide = Off) -> Style {
  { base: "#FFFFFF", accent: "#FFDB5C", size: 72, guide, }
}

///|
fn rgb(color : String) -> Bool {
  guard color.length() == 7 && color.has_prefix("#") else { return false }
  for c in color[1:] {
    if !c.is_ascii_hexdigit() {
      return false
    }
  }
  true
}

///|
pub fn style(
  base : String,
  accent : String,
  size : Int32,
  guide : Guide,
) -> Style? {
  guard rgb(base) && rgb(accent) && size >= 36 && size <= 108 else {
    return None
  }
  Some({ base: base.to_upper(), accent: accent.to_upper(), size, guide, })
}

///|
fn bgr(color : String) -> String {
  "&H00\{color[5:7]}\{color[3:5]}\{color[1:3]}"
}

///|
/// Keep unknown words visible. Only emit a guide when something was read.
pub fn pronunciation(
  text : String,
  guide : Guide,
  dict : Map[String, String],
) -> String {
  if guide is Off {
    return ""
  }
  let reading = StringBuilder()
  let mut found = false
  for segment in @reading.analyze(text, dict) {
    if segment.kana.is_empty() {
      reading.write_string(segment.text)
    } else {
      found = true
      reading.write_string(segment.kana)
    }
  }
  if !found {
    return ""
  }
  let line = reading.to_string()
  match guide {
    Off => ""
    Hiragana => line
    Katakana => @reading.katakana(line)
    Romaji => @reading.romaji(line)
  }
}
