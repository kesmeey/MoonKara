///|
fn visible_lines(
  song : @moonkara.Project,
  t : Int32,
  guides : Array[GuideLine],
  s : @ass.Style,
) -> String {
  let top = []
  let bottom = []
  for i, c in song.cues {
    if c.start_ms - 2000 > t {
      break
    }
    if t >= c.end_ms || t < @ass.display_start(song.cues, i, s) {
      continue
    }
    let item = styled_caption(c, t, guides[i], s)
    if s.alternate && i % 2 == 1 {
      bottom.push(item)
    } else {
      top.push(item)
    }
  }
  if !s.alternate || (top.is_empty() && bottom.is_empty()) {
    return top.join("<br>")
  }
  "<span class=\"lanePair\"><span>" +
  top.join("<br>") +
  "</span><span>" +
  bottom.join("<br>") +
  "</span></span>"
}

///|
fn Studio::show_countdown(self : Studio, t : Int32) -> Unit {
  for slot in self.mixer.slots {
    let s = slot.track.session
    if !slot.track.visible || !s.settings.countdown {
      continue
    }
    for i, cue in s.song.cues {
      if cue.start_ms - 2000 > t {
        break
      }
      if @ass.count_start(s.song.cues, i) is Some(start) &&
        t >= start &&
        t - start < 2000 {
        attr("countDots", "style", "color:" + s.settings.accent)
        text(
          "countDots",
          ["●●●●", "●●●", "●●", "●"][(t - start) / 500],
        )
        return
      }
    }
  }
  text("countDots", "")
}

///|
fn guides_for(
  song : @moonkara.Project,
  s : @ass.Style,
  words : Map[String, String],
  notes : @reading.Notes,
) -> Array[GuideLine] {
  Array::makei(song.cues.length(), i => {
    prepare_guide(song.cues[i], s, words, pins=notes.on_line(i))
  })
}

///|
priv struct GuideLine {
  roman : String
  line : @ass.ReadingLine
}

///|
fn prepare_guide(
  cue : @timeline.Cue,
  s : @ass.Style,
  words : Map[String, String],
  pins~ : Array[@reading.Pin] = [],
) -> GuideLine {
  let line = @ass.reading_line(cue, s, words, pins~)
  let roman = if s.guide is (Dual | Romaji) {
    @ass.pronunciation(cue.text, Romaji, words, pins~)
  } else {
    ""
  }
  { line, roman, }
}

///|
fn reading_span(
  run : @ass.ReadingRun,
  ms : Int32,
  s : @ass.Style,
  count : Int32,
) -> String {
  if run.ink.is_empty() {
    return escape_text(run.kana)
  }
  let spans = StringBuilder()
  for ink in run.ink {
    let pct = match s.effect {
      Sweep => {
        let length = (ink.end_ms - ink.start_ms).max(1)
        ((ms - ink.start_ms).max(0).min(length).to_double() *
        100.0 /
        length.to_double()).to_int()
      }
      Step => if ms >= ink.start_ms { 100 } else { 0 }
      Focus => if ms >= ink.start_ms && ms < ink.end_ms { 100 } else { 0 }
    }
    let accent = @ass.accent_at(s, ink.unit, count)
    spans.write_string(
      "<span class=\"kanaInk\" style=\"--fill:\{pct}%;--accent:\{accent}\">\{escape_text(ink.text)}</span>",
    )
  }
  spans.to_string()
}

///|
fn caption_style(s : @ass.Style) -> String {
  let rim = if s.rim > 0 {
    let r = s.rim.to_double() / s.size.to_double()
    ";--outside:drop-shadow(\{r}em 0 #daf3ff) drop-shadow(-\{r}em 0 #daf3ff) drop-shadow(0 \{r}em #daf3ff) drop-shadow(0 -\{r}em #daf3ff)"
  } else {
    ""
  }
  let name = s.font.replace_all(old="'", new="")
  "font-family:'\{name}',sans-serif\{rim};--base:\{s.base};--accent:\{s.accent};--scale:\{s.size.to_double()/72.0};--border:\{s.outline.to_double()/s.size.to_double()}em;--cast:\{s.shadow.to_double()/s.size.to_double()}em"
}

///|
/// A word can span multiple timed units, or occupy part of one. Intersect
/// both segmentations before adding ruby, preserving the original sweep.
fn lyric_line(
  cue : @timeline.Cue,
  ms : Int32,
  info : GuideLine,
  s : @ass.Style,
) -> String {
  let out = StringBuilder()
  let mut at = 0
  let mut unit = 0
  let mut first = 0
  let piece = fn(
    text : String,
    kana : String,
    scale : Int32,
    shift : Int32,
    tracked : Bool,
  ) {
    if !kana.is_empty() {
      out.write_string(
        if s.placement is Below && !(s.guide is Dual) {
          "<ruby class=\"under\">"
        } else {
          "<ruby>"
        },
      )
    }
    let stop = at + text.length()
    if cue.marks.is_empty() {
      out.write_string(escape_text(text))
    } else {
      while at < stop && unit < cue.marks.length() {
        let mark = cue.marks[unit]
        let boundary = first + mark.text.length()
        let end = stop.min(boundary)
        let elapsed = ms - mark.start_ms
        let duration = cue.unit_end(unit) - mark.start_ms
        let pct = match s.effect {
          Sweep => {
            let a = @ass.mark_time(cue, unit, at - first)
            let b = @ass.mark_time(cue, unit, end - first)
            let span = (b - a).max(1)
            ((ms - a).max(0).min(span).to_double() * 100.0 / span.to_double()).to_int()
          }
          Step => if elapsed >= 0 { 100 } else { 0 }
          Focus => if elapsed >= 0 && elapsed < duration { 100 } else { 0 }
        }
        let surface = escape_text(cue.text[at:end].to_owned())
        let color = if s.gradient.is_empty() {
          ""
        } else {
          ";--accent:" + @ass.accent_at(s, unit, cue.marks.length())
        }
        out.write_string(
          "<span class=\"sweep\" style=\"--fill:\{pct}%\{color}\">\{surface}</span>",
        )
        at = end
        if at == boundary {
          unit += 1
          first = boundary
        }
      }
    }
    at = stop
    if !kana.is_empty() {
      let tracking = if tracked { 0.08 } else { 0.0 }
      let ratio = scale.to_double() / (500.0 * (1.0 + tracking))
      out.write_string(
        "<rt style=\"letter-spacing:\{tracking}em;--kana-x:\{ratio};--kana-shift:\{shift.to_double()/500.0}em\">\{kana}</rt></ruby>",
      )
    }
  }
  let count = cue.marks.length()
  if !info.line.inline {
    piece(cue.text, "", 0, 0, false)
  } else {
    for part in info.line.runs {
      piece(
        part.text,
        reading_span(part, ms, s, count),
        part.scale,
        part.shift,
        part.kana.char_length() > 1,
      )
    }
  }
  let line = out.to_string()
  let kana = if !info.line.inline && !info.line.runs.is_empty() {
    "<span class=\"guide\">" +
    info.line.runs.map(run => reading_span(run, ms, s, count)).join("") +
    "</span>"
  } else {
    ""
  }
  let lower = if info.roman.is_empty() {
    ""
  } else {
    "<span class=\"guide\">\{escape_text(info.roman)}</span>"
  }
  if lower.is_empty() && kana.is_empty() {
    return line
  }
  let upper = if s.guide is Dual { kana } else { "" }
  let reading = if s.guide is (Dual | Romaji) { lower } else { kana }
  let pair = match (if s.guide is Dual { @ass.Below } else { s.placement }) {
    Above => reading + "<span>\{line}</span>"
    Below => "<span>\{line}</span>" + reading
  }
  "<span class=\"readingPair\">\{upper}\{pair}</span>"
}

///|
fn styled_caption(
  cue : @timeline.Cue,
  ms : Int32,
  info : GuideLine,
  settings : @ass.Style,
) -> String {
  let body = lyric_line(cue, ms, info, settings)
  let line = if settings.rim > 0 {
    "<span class=\"outerRim\">\{body}</span>"
  } else {
    body
  }
  let fade = settings.fade.min((cue.end_ms - cue.start_ms) / 2)
  let edge = (if settings.alternate { fade } else { ms - cue.start_ms })
    .min(cue.end_ms - ms)
    .max(0)
  if fade > 0 && edge < fade {
    "<span style=\"opacity:\{edge.to_double()/fade.to_double()}\">\{line}</span>"
  } else {
    line
  }
}

///|
fn style_sample(settings : @ass.Style) -> Unit {
  let cue : @timeline.Cue = {
    start_ms: 0,
    end_ms: 2300,
    text: "星の帰り道",
    marks: [
      { start_ms: 0, text: "星", },
      { start_ms: 500, text: "の", },
      { start_ms: 900, text: "帰り道", },
    ],
  }
  let guide = prepare_guide(cue, settings, {})
  attr("prefsSample", "style", caption_style(settings))
  markup(
    "prefsSample",
    "<span>" + styled_caption(cue, 700, guide, settings) + "</span>",
  )
}
