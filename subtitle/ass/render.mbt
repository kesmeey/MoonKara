///|
fn header(settings : Style) -> String {
  let script =
    #|[Script Info]
    #|ScriptType: v4.00+
    #|PlayResX: 1920
    #|PlayResY: 1080
    #|ScaledBorderAndShadow: yes
    #|WrapStyle: 0
    #|
    #|[V4+ Styles]
    #|Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
    $|Style: Default,Noto Sans CJK JP,\{settings.size},\{bgr(settings.base)},\{bgr(settings.base)},&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,4,1,\{settings.anchor},80,80,72,1
    $|Style: Karaoke,Noto Sans CJK JP,\{settings.size},\{bgr(settings.accent)},\{bgr(settings.base)},&H0019110F,&H80000000,-1,0,0,0,100,100,0,0,1,4,1,\{settings.anchor},80,80,72,1
    #|
    #|[Events]
    #|Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
  script
}

///|
fn two(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    n.to_string()
  }
}

///|
fn stamp(cs : Int32) -> String {
  let hours = cs / 360000
  let minutes = two(cs / 6000 % 60)
  let seconds = two(cs / 100 % 60)
  "\{hours}:\{minutes}:\{seconds}.\{two(cs % 100)}"
}

///|
fn centiseconds(ms : Int32) -> Int32 {
  // Round each absolute boundary once, without overflowing at Int32::max_value.
  ms / 10 + (if ms % 10 >= 5 { 1 } else { 0 })
}

///|
fn write_text(out : StringBuilder, text : String) -> Unit {
  for ch in text.replace_all(old="\r\n", new="\n").iter() {
    match ch {
      '\r' | '\n' => out.write_string("\\N")
      '{' => out.write_char('｛')
      '}' => out.write_char('｝')
      '\\' => out.write_char('＼')
      '\u0000' => out.write_char('\uFFFD')
      _ => out.write_char(ch)
    }
  }
}

///|
/// ASS transforms take milliseconds relative to the event. Each span
/// resets its own colour and switches on the rounded syllable boundaries.
/// One-millisecond transitions avoid libass treating (0,0) as the full cue.
fn focus_tag(
  out : StringBuilder,
  settings : Style,
  begin_cs : Int32,
  end_cs : Int32,
) -> Unit {
  let from = begin_cs.min(214748364) * 10
  let until = end_cs.min(214748364) * 10
  let base = bgr(settings.base)
  let accent = bgr(settings.accent)
  out.write_string("{\\rKaraoke")
  if from > 0 || until == from {
    out.write_string("\\1c\{base}&")
  }
  if until > from {
    if from > 0 {
      out.write_string("\\t(\{from-1},\{from},\\1c\{accent}&)")
    }
    out.write_string("\\t(\{until-1},\{until},\\1c\{base}&)")
  }
  out.write_char('}')
}

///|
/// Render timed lines as ASS v4+ without guessing syllable timings.
/// Boundaries round to the nearest centisecond, with a one-centisecond minimum.
/// Literal braces and backslashes become fullwidth characters to keep lyrics
/// separate from ASS commands. Font substitution is up to the subtitle player.
pub fn render(
  cues : Array[@timeline.Cue],
  settings~ : Style = defaults(),
  dictionary~ : Map[String, String] = {},
) -> String {
  let out = StringBuilder()
  out.write_string(header(settings))
  out.write_char('\n')
  for cue in cues {
    let start = centiseconds(cue.start_ms)
    let end = centiseconds(cue.end_ms).max(start + 1)
    let style = if cue.marks.is_empty() { "Default" } else { "Karaoke" }
    out.write_string(
      "Dialogue: 0,\{stamp(start)},\{stamp(end)},\{style},,0,0,0,,",
    )
    let guide = pronunciation(cue.text, settings.guide, dictionary)
    if !guide.is_empty() && settings.placement is Above {
      out.write_string(
        "{\\fs\{settings.size/2}\\bord2\\1c\{bgr(settings.base)}&}",
      )
      write_text(out, guide)
      out.write_string("\\N{\\r\{style}}")
    }
    if cue.marks.is_empty() {
      write_text(out, cue.text)
    } else {
      // Subtract rounded absolute times so that even hundreds of units
      // occupy exactly the event duration. Don't stretch sub-frame units.
      let mut cursor = centiseconds(cue.marks[0].start_ms)
      if cursor > start && !(settings.effect is Focus) {
        out.write_string("{\\k\{cursor - start}}\u{200B}")
      }
      for i, mark in cue.marks {
        let next = if i + 1 == cue.marks.length() {
          end
        } else {
          centiseconds(cue.marks[i + 1].start_ms)
        }
        match settings.effect {
          Sweep => out.write_string("{\\kf\{next - cursor}}")
          Step => out.write_string("{\\k\{next - cursor}}")
          Focus => focus_tag(out, settings, cursor - start, next - start)
        }
        write_text(out, mark.text)
        cursor = next
      }
    }
    if !guide.is_empty() && settings.placement is Below {
      // The final syllable must not stretch into the pronunciation line.
      if !cue.marks.is_empty() && !(settings.effect is Focus) {
        out.write_string("{\\k0}")
      }
      out.write_string("\\N{\\rDefault\\fs\{settings.size/2}\\bord2}")
      write_text(out, guide)
    }
    out.write_char('\n')
  }
  out.to_string()
}
