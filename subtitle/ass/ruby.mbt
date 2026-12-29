///|
/// A custom reading or lexical entry may span several karaoke marks. Use the
/// full line, never a mark at a time. Unmatched text passes through exactly.
pub fn ruby(
  text : String,
  dict : Map[String, String],
  pins~ : Array[@reading.Pin] = [],
) -> Array[@reading.Segment] {
  let result : Array[@reading.Segment] = []
  for part in @reading.analyze(text, dict, pins~) {
    // Matching kana is already visible in the lyrics. Treat half-width and
    // combining kana as their full-width equivalents for this check.
    if part.kana.is_empty() ||
      @reading.katakana(part.text) == @reading.katakana(part.kana) {
      result.push({ ..part, kana: "", })
      continue
    }
    // Do not repeat okurigana (e.g. 歌う → 歌[うた]う). A special reading
    // supplied for the whole word that does not match the suffix stays whole.
    let mut suffix = 0
    for i = part.text.length() - 1, j = part.kana.length() - 1
        i > 0 && j > 0
        i = i - 1, j = j - 1 {
      guard part.text.get_char(i) is Some(c) &&
        c is ('ぁ'..<='ゖ' | 'ァ'..<='ヶ' | 'ー') &&
        part.kana.get_char(j) is Some(k) &&
        @reading.katakana(c.to_string()) == @reading.katakana(k.to_string()) else {
        break
      }
      suffix += 1
    }
    if suffix == 0 {
      result.push(part)
    } else {
      let split = part.text.length() - suffix
      result.push({
        text: part.text[:split].to_owned(),
        kana: part.kana[:part.kana.length() - suffix].to_owned(),
        unknown: false,
      })
      result.push({
        text: part.text[split:].to_owned(),
        kana: "",
        unknown: false,
      })
    }
  }
  result
}

///|
/// Avoid misleading placements when a line would wrap or require severely
/// compressed type. These cases still get a conventional full-line guide.
pub fn ruby_fits(
  text : String,
  parts : Array[@reading.Segment],
  size : Int32,
) -> Bool {
  size > 0 &&
  text.length() <= 10 * (1760 / size) &&
  advance(text, true) <= 1760000 / size &&
  !text.contains_char('\n') &&
  !text.contains_char('\r') &&
  parts.all(part => part.kana.char_length() <= 4 * part.text.char_length())
}

///|
/// libass positions a karaoke run at an absolute centisecond offset
/// with \kt. Explicit offsets keep hidden padding and the two text bands
/// from advancing each other's clocks.
fn ink_markup(
  out : StringBuilder,
  run : ReadingRun,
  settings : Style,
  start : Int32,
  count : Int32,
) -> Unit {
  if run.ink.is_empty() {
    write_text(out, run.kana)
    return
  }
  for ink in run.ink {
    let begin = (centiseconds(ink.start_ms) - start).max(0)
    let end = centiseconds(ink.end_ms) - start
    let color = accent_at(settings, ink.unit, count)
    let base = bgr(settings.base)
    out.write_char('{')
    match settings.effect {
      Sweep | Step => {
        let tag = if settings.effect is Sweep { "kf" } else { "k" }
        out.write_string(
          "\\1c\{bgr(color)}&\\2c\{base}&\\kt\{begin}\\\{tag}\{(end-begin).max(0)}",
        )
      }
      Focus => focus_color(out, settings, color, begin, end, reading=true)
    }
    out.write_char('}')
    write_text(out, ink.text)
  }
}

///|
fn pad_reading(out : StringBuilder, width : Int32, clocked : Bool) -> Unit {
  if width <= 0 {
    return
  }
  let stop = if clocked { "\\k0" } else { "" }
  out.write_string("{\{stop}\\alpha&HFF&\\fsp0\\fscx\{scale_string(width)}}　")
}

///|
fn ruby_markup(
  out : StringBuilder,
  line : ReadingLine,
  settings : Style,
  start : Int32,
  count : Int32,
) -> Unit {
  let clocked = count > 0 && !(settings.effect is Focus)
  out.write_string(
    "{\\fscy50\\bord\{settings.outline/2}\\shad\{settings.shadow/2}}",
  )
  let mut pos = 0
  for run in line.runs {
    if run.kana.is_empty() {
      continue
    }
    pad_reading(out, run.left - pos, clocked)
    // libass scales letter spacing with fscx. Budget it within the
    // reading's advance so it cannot push the following word sideways.
    let tracked = run.kana.char_length() > 1
    let spacing = if tracked { settings.size * 8 / 14 } else { 0 }
    let scale = if tracked {
      (run.scale * 1000 + 540) / 1080
    } else {
      run.scale
    }
    out.write_string(
      "{\\alpha&H00&\\fsp\{scale_string(spacing)}\\fscx\{scale_string(scale)}}",
    )
    ink_markup(out, run, settings, start, count)
    pos = run.left + run.scale * run.kana.char_length()
  }
  pad_reading(out, line.width - pos, clocked)
}

///|
fn guide_markup(
  cue : @timeline.Cue,
  settings : Style,
  dictionary : Map[String, String],
  id : String,
  start : Int32,
  pins~ : Array[@reading.Pin] = [],
) -> String {
  if settings.guide is Off {
    return ""
  }
  let out = StringBuilder()
  let line = reading_line(cue, settings, dictionary, pins~)
  let count = cue.marks.length()
  if line.inline {
    ruby_markup(out, line, settings, start, count)
    return out.to_string()
  }
  let roman = if settings.guide is Romaji {
    pronunciation(cue.text, Romaji, dictionary, pins~)
  } else {
    ""
  }
  if line.runs.is_empty() && roman.is_empty() {
    return ""
  }
  let border = settings.outline / 2
  match settings.placement {
    Above =>
      out.write_string(
        "{\\fs\{settings.size/2}\\bord\{border}\\1c\{bgr(settings.base)}&}",
      )
    Below =>
      out.write_string("{\\rDefault\{id}\\fs\{settings.size/2}\\bord\{border}}")
  }
  if !roman.is_empty() {
    write_text(out, roman)
  } else {
    for run in line.runs {
      ink_markup(out, run, settings, start, count)
    }
  }
  out.to_string()
}
