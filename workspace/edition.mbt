///|
/// All source indices and text offsets refer to the unmodified session.
/// Keep them until the final sort so even several insertions are unambiguous.
priv struct EditionLine {
  origin : Int32
  cue : @timeline.Cue
  stop : Int32?
  weak : Array[Int32]
  estimated : Bool
  edited : Bool
  extra : Bool
  offset : Int32
}

///|
fn EditionLine::split(
  self : EditionLine,
  s : @moonkara.PauseSplit,
  limit : Int32,
) -> (EditionLine, EditionLine)? {
  let c = self.cue
  let text = c.text
  guard s.at > 0 &&
    s.at < text.length() &&
    text.get_char(s.at) is Some(_) &&
    s.left_end_ms > c.start_ms &&
    s.right_start_ms > s.left_end_ms &&
    s.right_start_ms - s.left_end_ms == s.gap_ms else {
    return None
  }
  let left = text[:s.at].trim_end(chars=" \t　").to_owned()
  let right = text[s.at:].trim_start(chars=" \t　").to_owned()
  guard !left.is_empty() && !right.is_empty() else { return None }
  let offset = text.length() - right.length()
  let a : Array[@timeline.Mark] = []
  let b : Array[@timeline.Mark] = []
  let mut end = c.end_ms
  if c.marks.is_empty() {
    // The four-second display cap is not a real release. A pause and
    // second phrase can both occur after it in the original window.
    if self.stop is None {
      guard s.right_start_ms < limit else { return None }
      end = s.right_start_ms + (limit - s.right_start_ms).min(4000)
    }
  } else {
    let mut cursor = 0
    for m in c.marks {
      let next = cursor + m.text.length()
      if next <= s.at {
        guard cursor < left.length() else { return None }
        a.push({ ..m, text: left[cursor:next.min(left.length())].to_owned(), })
      } else {
        guard cursor >= s.at && next > offset else { return None }
        b.push({ ..m, text: text[cursor.max(offset):next].to_owned(), })
      }
      cursor = next
    }
    guard a.last() is Some(last) &&
      b.get(0) is Some(first) &&
      s.left_end_ms - last.start_ms >= @moonkara.MIN_DRAG_MS &&
      first.start_ms >= s.right_start_ms else {
      return None
    }
  }
  guard end > s.right_start_ms else { return None }
  let cut = a.length()
  let first : EditionLine = {
    ..self,
    cue: { ..c, text: left, end_ms: s.left_end_ms, marks: a, },
    stop: Some(s.left_end_ms),
    weak: self.weak.filter(i => i < cut),
    edited: true,
  }
  let second : EditionLine = {
    ..self,
    cue: { start_ms: s.right_start_ms, text: right, end_ms: end, marks: b, },
    stop: if b.is_empty() {
      Some(end)
    } else {
      self.stop
    },
    weak: self.weak.filter(i => i >= cut).map(i => i - cut),
    edited: true,
    offset,
  }
  Some((first, second))
}

///|
/// Resolve all accepted relocations, repeats and pauses atomically. Repeats
/// use their own acoustic timings; no time scaling of the source is needed.
pub fn Session::apply_edition(
  self : Session,
  moves : Array[(Int32, @timeline.Cue, Array[Int32])],
  repeats : Array[(Int32, @timeline.Cue, Array[Int32])],
  splits : Array[@moonkara.PauseSplit],
) -> Result[Session, String] {
  let original = self.song.cues
  let lines : Array[EditionLine] = original.mapi((origin, cue) => {
    origin,
    cue,
    stop: self.song.stops.get(origin),
    weak: [],
    estimated: self.evidence.estimated.contains(origin),
    edited: false,
    extra: false,
    offset: 0,
  })
  for (row, unit) in self.evidence.weak {
    guard lines.get(row) is Some(item) else { return Err("evidence") }
    item.weak.push(unit)
  }
  for (items, extra) in [(moves, false), (repeats, true)] {
    for (row, cue, weak) in items {
      guard original.get(row) is Some(old) else { return Err("row") }
      guard !self.notes.locked.contains(row) else { return Err("locked") }
      guard extra || !lines[row].edited else { return Err("duplicate") }
      guard cue.text == old.text &&
        !cue.marks.is_empty() &&
        cue.marks.map(m => m.text).join("") == old.text else {
        return Err("text")
      }
      guard cue.start_ms >= 0 && cue.end_ms > cue.start_ms else {
        return Err("timing")
      }
      for i, m in cue.marks {
        guard m.start_ms >= cue.start_ms &&
          cue.unit_end(i) > m.start_ms &&
          cue.unit_end(i) - m.start_ms >= @moonkara.MIN_DRAG_MS else {
          return Err("timing")
        }
      }
      let item : EditionLine = {
        ..lines[row],
        cue,
        weak,
        estimated: false,
        edited: true,
        extra,
        stop: self.song.stops.get(row).map(_ => cue.end_ms),
      }
      if extra {
        lines.push(item)
      } else {
        lines[row] = item
      }
    }
  }
  let cuts : Map[Int32, Int32] = Map([])
  for s in splits {
    let row = s.row
    guard !cuts.contains(row) else { return Err("duplicate") }
    guard !self.notes.locked.contains(row) else { return Err("locked") }
    guard self.song.window_end(row) is Some(limit) &&
      lines[row].split(s, limit) is Some((a, b)) else {
      return Err("split")
    }
    cuts[row] = s.at
    for pin in self.notes.on_line(row) {
      guard pin.at + pin.word.length() <= a.cue.text.length() ||
        pin.at >= b.offset else {
        return Err("pin")
      }
    }
    lines[row] = a
    lines.push(b)
  }
  lines
  .mut_view()
  .stable_sort_by((a, b) => a.cue.start_ms.compare(b.cue.start_ms))
  let cues : Array[@timeline.Cue] = []
  let stops : Map[Int32, Int32] = Map([])
  let pins = []
  let locked = []
  let weak = []
  let estimated = []
  let mut row = -1
  let mut unit = 0
  let mut cursor = 0
  guard original.get(self.row) is Some(selected) else { return Err("position") }
  for j, m in selected.marks {
    if j >= self.unit {
      break
    }
    cursor += m.text.length()
  }
  let mut occupied = 0
  let mut changed = 0
  for i, line in lines {
    let c = line.cue
    let start = c.start_ms
    // Retain pre-existing parallel lyrics. Never introduce a new collision.
    guard start >= changed && (!line.edited || start >= occupied) else {
      return Err("overlap")
    }
    let mut end = c.end_ms
    if line.stop is Some(stop) {
      stops[i] = stop
    } else if c.marks.is_empty() {
      // Plain LRC ends at the next distinct line. Shorten its implicit
      // display when necessary, but do not stretch it into a new rest.
      let mut k = i + 1
      while k < lines.length() && lines[k].cue.start_ms == start {
        k += 1
      }
      if k < lines.length() {
        end = end.min(lines[k].cue.start_ms)
      }
      if end - start < 4000 &&
        (k == lines.length() || end < lines[k].cue.start_ms) {
        stops[i] = end
      }
    }
    if self.notes.locked.contains(line.origin) && end != c.end_ms {
      return Err("locked")
    }
    let until = line.stop.unwrap_or(end)
    occupied = occupied.max(until)
    if line.edited {
      changed = until
    }
    cues.push({ ..c, end_ms: end, })
    if self.notes.locked.contains(line.origin) {
      locked.push(i)
    }
    for pin in self.notes.on_line(line.origin) {
      if pin.at >= line.offset && pin.at < line.offset + c.text.length() {
        pins.push({ ..pin, row: i, at: pin.at - line.offset, })
      }
    }
    if line.estimated {
      estimated.push(i)
    }
    for j in line.weak {
      weak.push((i, j))
    }
    if !line.extra &&
      line.origin == self.row &&
      (line.offset == 0 || cursor >= cuts[line.origin]) {
      row = i
      unit = 0
      let mut at = line.offset
      for j, m in c.marks {
        unit = j
        at += m.text.length()
        if at > cursor {
          break
        }
      }
    }
  }
  guard @moonkara.from_cues(cues, stops) is Some(song) else {
    return Err("lyrics")
  }
  let result = {
    ..self,
    song,
    row,
    unit,
    notes: { pins, locked, },
    evidence: { weak, estimated, },
  }
  guard decode_session(result.document()) is Ok(_) else {
    return Err("metadata")
  }
  Ok(result)
}
