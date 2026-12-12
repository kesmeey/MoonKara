///|
pub(all) struct Track {
  cues : Array[@timeline.Cue]
  settings : Style
  dictionary : Map[String, String]
}

///|
fn suffix(index : Int32) -> String {
  if index == 0 {
    ""
  } else {
    (index + 1).to_string()
  }
}

///|
fn header(tracks : Array[Track]) -> String {
  let styles = StringBuilder()
  for i, track in tracks {
    let settings = track.settings
    let id = suffix(i)
    let template =
      $|Style: Default\{id},Noto Sans CJK JP,\{settings.size},\{bgr(settings.base)},\{bgr(settings.base)},&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,\{settings.outline},\{settings.shadow},\{settings.anchor},80,80,72,1
      $|Style: Karaoke\{id},Noto Sans CJK JP,\{settings.size},\{bgr(settings.accent)},\{bgr(settings.base)},&H0019110F,&H80000000,-1,0,0,0,100,100,0,0,1,\{settings.outline},\{settings.shadow},\{settings.anchor},80,80,72,1
    styles.write_string(template)
    styles.write_char('\n')
  }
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
    $|\{styles.to_string()}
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
  id : String,
  color : String,
  begin_cs : Int32,
  end_cs : Int32,
) -> Unit {
  let from = begin_cs.min(214748364) * 10
  let until = end_cs.min(214748364) * 10
  let base = bgr(settings.base)
  let accent = bgr(color)
  out.write_string("{\\rKaraoke\{id}")
  if from > 0 || until == from {
    out.write_string("\\1c\{base}&")
  } else if color != settings.accent {
    out.write_string("\\1c\{accent}&")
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
  render_tracks([{ cues, settings, dictionary, }])
}

///|
/// Write one script with independent style names for every visible track.
/// No position tags are necessary. The player can resolve collisions.
pub fn render_tracks(tracks : Array[Track]) -> String {
  if tracks.is_empty() {
    return render([])
  }
  let out = StringBuilder()
  out.write_string(header(tracks))
  out.write_char('\n')
  for i, track in tracks {
    render_track(out, track, suffix(i))
  }
  out.to_string()
}

///|
fn render_track(out : StringBuilder, track : Track, id : String) -> Unit {
  let { cues, settings, dictionary, } = track
  for cue in cues {
    let start = centiseconds(cue.start_ms)
    let end = centiseconds(cue.end_ms).max(start + 1)
    let style = if cue.marks.is_empty() {
      "Default" + id
    } else {
      "Karaoke" + id
    }
    out.write_string(
      "Dialogue: 0,\{stamp(start)},\{stamp(end)},\{style},,0,0,0,,",
    )
    if settings.fade > 0 {
      // A centisecond is 10 ms. Clip each end to half the displayed
      // duration, avoiding overflow for unusually long cues.
      let fade = settings.fade.min((end - start).min(200) * 5)
      out.write_string("{\\fad(\{fade},\{fade})}")
    }
    let guide = guide_markup(cue.text, settings, dictionary, id)
    if !guide.is_empty() && settings.placement is Above {
      out.write_string(guide)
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
        let color = accent_at(settings, i, cue.marks.length())
        if color != settings.accent && !(settings.effect is Focus) {
          out.write_string("{\\1c\{bgr(color)}&}")
        }
        match settings.effect {
          Sweep => out.write_string("{\\kf\{next - cursor}}")
          Step => out.write_string("{\\k\{next - cursor}}")
          Focus =>
            focus_tag(out, settings, id, color, cursor - start, next - start)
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
      out.write_string("\\N")
      out.write_string(guide)
    }
    out.write_char('\n')
  }
}
