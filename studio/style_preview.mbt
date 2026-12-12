///|
priv struct GuideLine {
  guide : String
  ruby : Array[@reading.Segment]
}

///|
fn prepare_guide(
  text : String,
  s : @ass.Style,
  words : Map[String, String],
) -> GuideLine {
  if s.guide is Ruby {
    let parts = @ass.ruby(text, words)
    if parts.any(p => !p.kana.is_empty()) &&
      !@ass.ruby_fits(text, parts, s.size) {
      { guide: @ass.pronunciation(text, Hiragana, words), ruby: [], }
    } else {
      { guide: "", ruby: parts, }
    }
  } else {
    { guide: @ass.pronunciation(text, s.guide, words), ruby: [], }
  }
}

///|
fn caption_style(s : @ass.Style) -> String {
  "--base:\{s.base};--accent:\{s.accent};--scale:\{s.size.to_double()/72.0};--border:\{s.outline.to_double()/s.size.to_double()}em;--cast:\{s.shadow.to_double()/s.size.to_double()}em"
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
  let piece = fn(text : String, kana : String) {
    if !kana.is_empty() {
      out.write_string(
        if s.placement is Below {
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
            let progress = elapsed.max(0).min(duration).to_double() *
              mark.text.length().to_double() /
              duration.to_double()
            ((progress - (at - first).to_double()) *
            100.0 /
            (end - at).to_double())
            .min(100.0)
            .max(0.0)
            .to_int()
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
      out.write_string("<rt>\{escape_text(kana)}</rt></ruby>")
    }
  }
  if info.ruby.is_empty() {
    piece(cue.text, "")
  } else {
    for part in info.ruby {
      piece(part.text, part.kana)
    }
  }
  let line = out.to_string()
  if info.guide.is_empty() {
    return line
  }
  let reading = "<span class=\"guide\">\{escape_text(info.guide)}</span>"
  let pair = match s.placement {
    Above => reading + "<span>\{line}</span>"
    Below => "<span>\{line}</span>" + reading
  }
  "<span class=\"readingPair\">\{pair}</span>"
}

///|
fn styled_caption(
  cue : @timeline.Cue,
  ms : Int32,
  info : GuideLine,
  settings : @ass.Style,
) -> String {
  let line = lyric_line(cue, ms, info, settings)
  let fade = settings.fade.min((cue.end_ms - cue.start_ms) / 2)
  let edge = (ms - cue.start_ms).min(cue.end_ms - ms).max(0)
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
  let guide = prepare_guide(cue.text, settings, {})
  attr("prefsSample", "style", caption_style(settings))
  markup(
    "prefsSample",
    "<span>" + styled_caption(cue, 700, guide, settings) + "</span>",
  )
}
