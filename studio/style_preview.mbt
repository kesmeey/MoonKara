///|
/// The main preview and template preview share the same time-to-colour map.
fn styled_caption(
  cue : @timeline.Cue,
  ms : Int32,
  guide : String,
  settings : @ass.Style,
) -> String {
  let out = StringBuilder()
  if cue.marks.is_empty() {
    out.write_string(escape_text(cue.text))
  }
  for i, mark in cue.marks {
    let elapsed = ms - mark.start_ms
    let duration = cue.unit_end(i) - mark.start_ms
    let pct = match settings.effect {
      Sweep =>
        (100.0 * elapsed.max(0).to_double() / duration.to_double())
        .min(100.0)
        .to_int()
      Step => if elapsed >= 0 { 100 } else { 0 }
      Focus => if elapsed >= 0 && elapsed < duration { 100 } else { 0 }
    }
    out.write_string(
      "<span class=\"sweep\" style=\"--fill:\{pct}%\">\{escape_text(mark.text)}</span>",
    )
  }
  let line = out.to_string()
  if guide.is_empty() {
    return line
  }
  let reading = "<span class=\"guide\">\{escape_text(guide)}</span>"
  let pair = match settings.placement {
    Above => reading + "<span>\{line}</span>"
    Below => "<span>\{line}</span>" + reading
  }
  "<span class=\"readingPair\">\{pair}</span>"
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
  let guide = @ass.pronunciation(cue.text, settings.guide, {})
  attr(
    "prefsSample",
    "style",
    "--base:\{settings.base};--accent:\{settings.accent};--scale:\{settings.size.to_double()/72.0}",
  )
  markup("prefsSample", styled_caption(cue, 700, guide, settings))
}
