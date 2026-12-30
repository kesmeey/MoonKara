///|
/// A voice owns its own timing, reading overrides and review coordinates.
pub struct VoicePart {
  song : Project
  notes : @reading.Notes
  weak : Array[(Int32, Int32)]
  estimated : Array[Int32]
}

///|
/// UTF-16 offset of the response. Automatic discovery only uses a
/// parenthesized suffix. An explicit selection may also use a space.
pub fn response_boundary(text : String, space~ : Bool = true) -> Int32? {
  let s = text.trim_end(chars=" \t　")
  let mut pos = 0
  let mut gap = None
  let mut bracket = None
  let mut depth = 0
  let mut seen = false
  for c in s {
    if c is ('（' | '(') {
      if depth == 0 {
        bracket = Some(pos)
      }
      depth += 1
    } else if c is ('）' | ')') && depth > 0 {
      depth -= 1
    }
    if c.is_whitespace() {
      if depth == 0 && seen && gap is None {
        gap = Some(pos)
      }
    } else {
      seen = true
    }
    pos += if c.to_int() > 65535 { 2 } else { 1 }
  }
  if bracket is Some(i) &&
    depth == 0 &&
    !text[:i].trim(chars=" \t　").is_empty() &&
    s.length() > i + 2 &&
    (
      (text[i:].has_prefix("（") && s.has_suffix("）")) ||
      (text[i:].has_prefix("(") && s.has_suffix(")"))
    ) &&
    !text[i + 1:s.length() - 1].trim(chars=" \t　").is_empty() {
    return Some(i)
  }
  if space && gap is Some(i) {
    return Some(text.length() - text[i:].trim_start(chars=" \t　").length())
  }
  None
}

///|
priv struct VoiceRow {
  source : Int32
  cue : @timeline.Cue
  from_text : Int32
  from_mark : Int32
  stop : Int32?
}

///|
/// A timed split must coincide with a mark boundary. A separating space
/// can belong to either mark. Untimed lines get a provisional line start
/// but no invented word timestamps.
fn split_voice_row(row : VoiceRow, at : Int32) -> (VoiceRow, VoiceRow)? {
  let c = row.cue
  let left = c.text[:at].trim_end(chars=" \t　").length()
  let (a, b, time, n) = if c.marks.is_empty() {
    let first = c.text[:left].to_owned().char_length()
    let last = c.text[at:].to_owned().char_length()
    let span = c.end_ms - c.start_ms
    guard first > 0 && last > 0 && span >= 2 * MIN_DRAG_MS else { return None }
    let fraction = (span.to_int64() *
    first.to_int64() /
    (first + last).to_int64()).to_int()
    (
      left,
      at,
      c.start_ms + fraction.clamp(min=MIN_DRAG_MS, max=span - MIN_DRAG_MS),
      0,
    )
  } else {
    let mut pos = 0
    let mut unit = 0
    while unit < c.marks.length() && pos < left {
      pos += c.marks[unit].text.length()
      unit += 1
    }
    guard unit > 0 && unit < c.marks.length() && pos <= at else { return None }
    (pos, pos, c.marks[unit].start_ms, unit)
  }
  let lead = {
    ..c,
    text: c.text[:a].to_owned(),
    end_ms: time,
    marks: c.marks[:n].to_owned(),
  }
  let response = {
    ..c,
    text: c.text[b:].to_owned(),
    start_ms: time,
    marks: c.marks[n:].to_owned(),
  }
  Some(
    (
      { ..row, cue: lead, stop: Some(time), },
      { ..row, cue: response, from_text: b, from_mark: n, },
    ),
  )
}

///|
fn Project::voice_part(
  self : Project,
  rows : Array[VoiceRow],
  notes : @reading.Notes,
  weak : Array[(Int32, Int32)],
  estimated : Array[Int32],
) -> Result[VoicePart, String] {
  let cues = rows.map(r => r.cue)
  let stops : Map[Int32, Int32] = Map([])
  let indexes : Map[Int32, Int32] = Map([])
  for i, r in rows {
    indexes[r.source] = i
    if r.stop is Some(stop) {
      stops[i] = stop
    } else if r.cue.marks.is_empty() {
      // Only add a stop when the response cut moved this anchor or
      // removed the next entrance. An untouched four-second display
      // cap must not become a hard limit for future acoustic alignment.
      if r.from_text > 0 ||
        (
          self.cues.get(r.source + 1) is Some(before) &&
          (i + 1 == rows.length() || cues[i + 1].start_ms > before.start_ms)
        ) {
        stops[i] = r.cue.end_ms
      }
    } else if self.cues.get(r.source + 1) is Some(next) &&
      next.start_ms >= r.cue.end_ms &&
      (i + 1 == rows.length() || cues[i + 1].start_ms > next.start_ms) {
      stops[i] = next.start_ms
    }
  }
  let song : Project = { cues, stops, }
  guard song.safe_edit() else { return Err("overlap") }
  let pins = []
  for p in notes.pins {
    guard indexes.get(p.row) is Some(i) else { continue }
    let begin = rows[i].from_text
    let end = begin + cues[i].text.length()
    if p.at >= end || p.at + p.word.length() <= begin {
      continue
    }
    let pin = { ..p, row: i, at: p.at - begin, }
    guard pin.fits(cues[i].text) else { return Err("boundary") }
    pins.push(pin)
  }
  let flags = []
  for (row, unit) in weak {
    if indexes.get(row) is Some(i) {
      let j = unit - rows[i].from_mark
      if j >= 0 && j < cues[i].marks.length() {
        flags.push((i, j))
      }
    }
  }
  let remap = fn(input : Array[Int32]) {
    let result = []
    for row in input {
      if indexes.get(row) is Some(i) {
        result.push(i)
      }
    }
    result
  }
  Ok({
    song,
    notes: { pins, locked: remap(notes.locked), },
    weak: flags,
    estimated: remap(estimated),
  })
}

///|
/// Move whole rows into a separate response track, or split marked
/// response suffixes. Return a pair of independent drafts, atomically.
pub fn Project::split_responses(
  self : Project,
  rows : Array[Int32],
  notes~ : @reading.Notes = @reading.empty_notes(),
  weak~ : Array[(Int32, Int32)] = [],
  estimated~ : Array[Int32] = [],
  inline~ : Bool = false,
) -> Result[(VoicePart, VoicePart), String] {
  let picked : Map[Int32, Bool] = Map([])
  for row in rows {
    guard row >= 0 && row < self.cues.length() else {
      return Err("invalid_rows")
    }
    picked[row] = true
  }
  let lead = []
  let response = []
  let auto = inline && rows.is_empty()
  for i, c in self.cues {
    let r : VoiceRow = {
      source: i,
      cue: { ..c, marks: c.marks.copy(), },
      from_text: 0,
      from_mark: 0,
      stop: self.stops.get(i),
    }
    if !auto && !picked.contains(i) {
      lead.push(r)
    } else if !inline {
      response.push(r)
    } else if response_boundary(c.text, space=!auto) is Some(at) {
      if notes.locked.contains(i) {
        return Err("locked")
      }
      guard split_voice_row(r, at) is Some((a, b)) else {
        return Err("boundary")
      }
      lead.push(a)
      response.push(b)
    } else if auto {
      lead.push(r)
    } else {
      return Err("no_split")
    }
  }
  guard !lead.is_empty() && !response.is_empty() else {
    return Err("empty_part")
  }
  match self.voice_part(lead, notes, weak, estimated) {
    Err(e) => Err(e)
    Ok(a) => self.voice_part(response, notes, weak, estimated).map(b => (a, b))
  }
}
