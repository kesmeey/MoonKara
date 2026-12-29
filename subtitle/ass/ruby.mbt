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
/// ASS has no native ruby markup. For each annotation, fit a half-height run
/// into the same number of ideographic cells as its surface. Transparent
/// glyphs in gaps reserve the actual advances of kana and punctuation. The
/// default proportional Latin face uses the surface advance, not its letter count. Keeping
/// both bands in one event preserves the player's anchors and karaoke clock.
fn ruby_markup(
  out : StringBuilder,
  parts : Array[@reading.Segment],
  settings : Style,
  bold : Bool,
) -> Unit {
  let base = bgr(settings.base)
  out.write_string(
    "{\\fscy50\\bord\{settings.outline/2}\\shad\{settings.shadow/2}\\1c\{base}&\\2c\{base}&}",
  )
  for part in parts {
    if part.kana.is_empty() {
      out.write_string("{\\alpha&HFF&\\fscx100}")
      write_text(out, part.text)
      continue
    }
    let width = advance(part.text, bold)
    let count = part.kana.char_length()
    let scale = (width / count).min(500)
    let space = (width - scale * count) / 2
    let pad = if space > 0 {
      "{\\alpha&HFF&\\fscx\{scale_string(space)}}　"
    } else {
      ""
    }
    out.write_string(pad)
    out.write_string("{\\alpha&H00&\\fscx\{scale_string(scale)}}")
    write_text(out, part.kana)
    out.write_string(pad)
  }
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
fn guide_markup(
  text : String,
  settings : Style,
  dictionary : Map[String, String],
  id : String,
  pins~ : Array[@reading.Pin] = [],
) -> String {
  if settings.guide is Off {
    return ""
  }
  let out = StringBuilder()
  let mode = if settings.guide is Ruby {
    let parts = ruby(text, dictionary, pins~)
    if !parts.any(part => !part.kana.is_empty()) {
      return ""
    }
    let bold = id.has_prefix("Karaoke")
    let measured = settings.font.to_lower() == "noto sans cjk jp"
    let unknown = !measured &&
      parts.any(p => {
        !p.kana.is_empty() && p.text.iter().any(c => c.is_ascii_alphabetic())
      })
    if !unknown &&
      ruby_fits(text, parts, settings.size) &&
      parts.all(p => p.kana.char_length() * 190 <= advance(p.text, bold)) {
      ruby_markup(out, parts, settings, bold)
      return out.to_string()
    }
    Hiragana
  } else {
    settings.guide
  }
  let guide = pronunciation(text, mode, dictionary, pins~)
  if guide.is_empty() {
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
  write_text(out, guide)
  out.to_string()
}
