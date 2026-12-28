///|
pub(all) enum Guide {
  Off
  Hiragana
  Katakana
  Romaji
  Ruby
  Dual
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
  // ASS alignment uses the numeric keypad layout, with 2 at bottom center.
  anchor : Int32
  outline : Int32
  shadow : Int32
  fade : Int32
  gradient : String
  middle : String
  rim : Int32
  countdown : Bool
  alternate : Bool
  font : String
}

///|
pub fn defaults(
  guide~ : Guide = Off,
  effect~ : Effect = Sweep,
  placement~ : Placement = Above,
) -> Style {
  {
    base: "#FFFFFF",
    accent: "#FFDB5C",
    size: 72,
    guide,
    effect,
    placement,
    anchor: 2,
    outline: 4,
    shadow: 1,
    fade: 0,
    gradient: "",
    middle: "",
    rim: 0,
    countdown: false,
    alternate: false,
    font: "Noto Sans CJK JP",
  }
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
        anchor: 2,
        outline: 4,
        shadow: 1,
        fade: 0,
        gradient: "",
        middle: "",
        rim: 0,
        countdown: false,
        alternate: false,
        font: "Noto Sans CJK JP",
      }
    Aurora =>
      {
        base: "#E2E9FF",
        accent: "#70F2D0",
        size: 68,
        guide: Romaji,
        effect: Focus,
        placement: Below,
        anchor: 2,
        outline: 4,
        shadow: 1,
        fade: 0,
        gradient: "",
        middle: "",
        rim: 0,
        countdown: false,
        alternate: false,
        font: "Noto Sans CJK JP",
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
  anchor~ : Int32 = 2,
  outline~ : Int32 = 4,
  shadow~ : Int32 = 1,
  fade~ : Int32 = 0,
  gradient~ : String = "",
  middle~ : String = "",
  rim~ : Int32 = 0,
  countdown~ : Bool = false,
  alternate~ : Bool = false,
  font~ : String = "Noto Sans CJK JP",
) -> Style? {
  guard font.length() <= 100 &&
    !font.trim().is_empty() &&
    font
    .iter()
    .all(c => {
      !c.is_control() &&
      (
        c.is_ascii_alphabetic() ||
        c.is_ascii_digit() ||
        " .-_".contains_char(c) ||
        (c.to_int() >= 128 && c != '\u2028' && c != '\u2029')
      )
    }) &&
    rim >= 0 &&
    rim <= 8 &&
    (middle.is_empty() || rgb(middle)) &&
    rgb(base) &&
    rgb(accent) &&
    size >= 36 &&
    size <= 108 &&
    anchor >= 1 &&
    anchor <= 9 &&
    outline >= 0 &&
    outline <= 10 &&
    shadow >= 0 &&
    shadow <= 8 &&
    fade >= 0 &&
    fade <= 1000 &&
    (gradient.is_empty() || rgb(gradient)) else {
    return None
  }
  Some({
    base: base.to_upper(),
    accent: accent.to_upper(),
    size,
    guide,
    effect,
    placement,
    anchor,
    outline,
    shadow,
    fade,
    gradient: gradient.to_upper(),
    middle: middle.to_upper(),
    rim,
    countdown,
    alternate,
    font: font.trim().to_owned(),
  })
}

///|
fn bgr(color : String) -> String {
  "&H00\{color[5:7]}\{color[3:5]}\{color[1:3]}"
}

///|
/// All style colors are validated, uppercase #RRGGBB strings.
fn byte_at(color : String, offset : Int32) -> Int32 {
  let digit = fn(i) {
    let c = color.get_char(i).unwrap()
    if c <= '9' {
      c.to_int() - '0'.to_int()
    } else {
      c.to_int() - 'A'.to_int() + 10
    }
  }
  digit(offset) * 16 + digit(offset + 1)
}

///|
/// Interpolate by timed unit, not by character or duration. The browser and
/// subtitle file must pick identical RGB values for every highlighted unit.
pub fn accent_at(settings : Style, index : Int32, count : Int32) -> String {
  if settings.gradient.is_empty() || count <= 1 || index <= 0 {
    return settings.accent
  }
  if index >= count - 1 {
    return settings.gradient
  }
  let half = !settings.middle.is_empty()
  let tail = half && 2 * index > count - 1
  let from = if tail { settings.middle } else { settings.accent }
  let to = if half && !tail { settings.middle } else { settings.gradient }
  let span = (count - 1).to_double()
  let step = if half {
    index.to_double() * 2.0 - (if tail { span } else { 0.0 })
  } else {
    index.to_double()
  }
  let result = StringBuilder()
  result.write_char('#')
  for offset in [1, 3, 5] {
    let a = byte_at(from, offset)
    let b = byte_at(to, offset)
    let c = ((a.to_double() * (span - step) + b.to_double() * step + span / 2.0) /
    span).to_int()
    result.write_string(c.to_string(radix=16).pad_start(2, '0'))
  }
  result.to_string().to_upper()
}

///|
/// Keep unknown words visible. Only emit a guide when something was read.
pub fn pronunciation(
  text : String,
  guide : Guide,
  dict : Map[String, String],
  pins~ : Array[@reading.Pin] = [],
) -> String {
  if guide is (Off | Ruby) {
    return ""
  }
  let reading = StringBuilder()
  let mut found = false
  for segment in @reading.analyze(text, dict, pins~) {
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
    Off | Ruby => ""
    Hiragana => line
    Katakana => @reading.katakana(line)
    Dual | Romaji => @reading.romaji(line)
  }
}
