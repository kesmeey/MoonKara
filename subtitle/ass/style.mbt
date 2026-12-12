///|
pub(all) enum Guide {
  Off
  Hiragana
  Katakana
  Romaji
}

///|
pub(all) enum Effect {
  Sweep
  Step
  Focus
}

///|
pub(all) enum Placement {
  Above
  Below
}

///|
pub(all) enum Preset {
  Starlight
  Sakura
  Aurora
}

///|
pub struct Style {
  base : String
  accent : String
  size : Int32
  guide : Guide
  effect : Effect
  placement : Placement
}

///|
pub fn defaults(
  guide~ : Guide = Off,
  effect~ : Effect = Sweep,
  placement~ : Placement = Above,
) -> Style {
  { base: "#FFFFFF", accent: "#FFDB5C", size: 72, guide, effect, placement, }
}

///|
pub fn preset(name : Preset) -> Style {
  match name {
    Starlight => defaults()
    Sakura =>
      {
        base: "#FFF4F7",
        accent: "#FF89AB",
        size: 76,
        guide: Hiragana,
        effect: Step,
        placement: Above,
      }
    Aurora =>
      {
        base: "#E2E9FF",
        accent: "#70F2D0",
        size: 68,
        guide: Romaji,
        effect: Focus,
        placement: Below,
      }
  }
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
  effect~ : Effect = Sweep,
  placement~ : Placement = Above,
) -> Style? {
  guard rgb(base) && rgb(accent) && size >= 36 && size <= 108 else {
    return None
  }
  Some({
    base: base.to_upper(),
    accent: accent.to_upper(),
    size,
    guide,
    effect,
    placement,
  })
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
