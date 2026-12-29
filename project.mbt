///|
/// The in-memory project keeps file I/O outside the portable library.
pub struct Project {
  cues : Array[@timeline.Cue]
  stops : Map[Int32, Int32]
}

///|
pub(all) enum ImportError {
  InvalidLines(Array[@lrc.Issue])
  EmptyLyrics
  InvalidStart(Int32)
}

///|
/// Require a complete import. Use the LRC package directly for partial
/// results, for example to annotate individual lines in a text editor.
pub fn from_lrc(text : String) -> Result[Project, ImportError] {
  let doc = @lrc.parse(text)
  if !doc.issues.is_empty() {
    return Err(InvalidLines(doc.issues))
  }
  if doc.lines.is_empty() {
    return Err(EmptyLyrics)
  }
  let lines : Array[@timeline.Line] = doc.lines.map(e => {
    start_ms: e.start_ms,
    text: e.text,
  })
  let cues = match @timeline.schedule(lines) {
    Ok(cues) => cues
    Err(time) => return Err(InvalidStart(time))
  }
  let stops : Map[Int32, Int32] = Map([])
  for i, entry in doc.lines {
    if entry.stop_ms is Some(stop) {
      stops[i] = stop
      cues[i] = { ..cues[i], end_ms: stop, }
    }
    if entry.marks.is_empty() {
      continue
    }
    let marks : Array[@timeline.Mark] = entry.marks.map(m => {
      start_ms: m.start_ms,
      text: m.text,
    })
    let last = marks[marks.length() - 1].start_ms
    let end_ms = match entry.end_ms {
      Some(end) => end
      None if last < cues[i].end_ms => cues[i].end_ms
      None if last == @int.MAX_VALUE => return Err(InvalidStart(last))
      // A long sung line may outlive the four-second plain-text default.
      None => last + (1000).min(@int.MAX_VALUE - last)
    }
    cues[i] = {
      ..cues[i],
      end_ms: end_ms.min(entry.stop_ms.unwrap_or(end_ms)),
      marks,
    }
  }
  Ok({ cues, stops, })
}

///|
pub fn Project::to_ass(self : Project) -> String {
  @ass.render(self.cues)
}

///|
pub fn Project::timed_count(self : Project) -> Int32 {
  self.cues.count_if(cue => !cue.marks.is_empty())
}

///|
fn stamp(ms : Int32) -> String {
  let minutes = (ms / 60000).to_string().pad_start(2, '0')
  let seconds = (ms / 1000 % 60).to_string().pad_start(2, '0')
  let fraction = (ms % 1000).to_string().pad_start(3, '0')
  "\{minutes}:\{seconds}.\{fraction}"
}

///|
/// Export a normalized lyric track. Offsets are already reflected in time
/// values. Retain plain rows without inventing time tags for their words.
pub fn Project::to_lrc(self : Project) -> String {
  let out = StringBuilder()
  for i, cue in self.cues {
    out.write_string("[\{stamp(cue.start_ms)}]")
    if cue.marks.is_empty() {
      out.write_string(cue.text)
    } else {
      for mark in cue.marks {
        out.write_string("<\{stamp(mark.start_ms)}>\{mark.text}")
      }
      out.write_string("<\{stamp(cue.end_ms)}>")
    }
    out.write_char('\n')
    if self.stops.get(i) is Some(stop) &&
      (i + 1 == self.cues.length() || self.cues[i + 1].start_ms != cue.start_ms) {
      out.write_string("[\{stamp(stop)}]\n")
    }
  }
  out.to_string()
}
