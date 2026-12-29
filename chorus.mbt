///|
fn reliable_copy(a : @timeline.Cue, b : @timeline.Cue) -> Bool {
  if a.text != b.text ||
    a.marks.length() != b.marks.length() ||
    a.marks.length() < 2 {
    return false
  }
  let len_a = a.end_ms - a.marks[0].start_ms
  let len_b = b.end_ms - b.marks[0].start_ms
  let ratio = len_a.to_double() / len_b.to_double()
  if ratio < 0.8 || ratio > 1.25 {
    return false
  }
  for j, m in a.marks {
    if m.text != b.marks[j].text || b.unit_end(j) - b.marks[j].start_ms < 60 {
      return false
    }
  }
  true
}

///|
fn no_break(audio : @audio.Envelope?, a : Int32, b : Int32) -> Bool {
  guard audio is Some(w) else { return true }
  let mut count = 0
  let mut peak = 0.0
  let first = a / 10
  let last = (b / 10).min(w.energy.length())
  if first >= last {
    return false
  }
  for i in first..<last {
    peak = peak.max(w.energy[i])
  }
  let floor = (peak * 0.015).max(0.00008).min(0.002)
  for i in first..<last {
    if w.energy[i] < floor {
      count += 1
      if count >= 25 {
        return false
      }
    } else {
      count = 0
    }
  }
  true
}

///|
/// A repeated phrase transfers proportions, never its absolute place in the song.
/// Only explicitly weak interior boundaries can move. Strong onsets bound a run.
pub fn Project::repair_phrases(
  self : Project,
  weak : Array[(Int32, Int32)],
  notes : @reading.Notes,
  audio : @audio.Envelope?,
  first~ : Int32 = 0,
  last~ : Int32 = 2147483647,
  force~ : Bool = false,
) -> (Project, Int32) {
  let affected : Map[(Int32, Int32), Bool] = Map([])
  let unreliable : Map[Int32, Bool] = Map([])
  for key in weak {
    affected[key] = true
    unreliable[key.0] = true
  }
  let sources : Map[String, Array[Int32]] = Map([])
  for i, c in self.cues {
    if !unreliable.contains(i) && c.marks.length() > 1 {
      if !sources.contains(c.text) {
        sources[c.text] = []
      }
      sources[c.text].push(i)
    }
  }
  let cues = self.cues.copy()
  let mut changed = 0
  for i, c in self.cues {
    if i < first ||
      i > last ||
      notes.locked.contains(i) ||
      !unreliable.contains(i) ||
      c.marks.length() < 2 {
      continue
    }
    let key = notes.on_line(i).map(p => (p.at, p.kana, p.word))
    let mut best : @timeline.Cue? = None
    let mut gap = 2147483647
    for j in sources.get(c.text).unwrap_or([]) {
      let source = self.cues[j]
      if (i - j).abs() < gap &&
        reliable_copy(c, source) &&
        key == notes.on_line(j).map(p => (p.at, p.kana, p.word)) {
        best = Some(source)
        gap = (i - j).abs()
      }
    }
    let marks = c.marks.copy()
    let mut j = 1
    while j < marks.length() {
      if !affected.contains((i, j)) {
        j += 1
        continue
      }
      let left = j - 1
      while j < marks.length() && affected.contains((i, j)) {
        j += 1
      }
      let right = j
      let a = c.marks[left].start_ms
      let b = c.unit_end(right - 1)
      let mut dense = false
      for k in left..<right {
        if c.unit_end(k) - c.marks[k].start_ms < 60 {
          dense = true
        }
      }
      if (!dense && !force) ||
        b - a < (right - left) * 60 ||
        !no_break(audio, a, b) ||
        (force && best is None) {
        continue
      }
      let mut previous = a
      for k in (left + 1)..<right {
        let fraction = match best {
          None => (k - left).to_double() / (right - left).to_double()
          Some(source) => {
            let r = source.marks[left].start_ms
            (source.marks[k].start_ms - r).to_double() /
            (source.unit_end(right - 1) - r).to_double()
          }
        }
        let at = (a + ((b - a).to_double() * fraction).to_int())
          .max(previous + 40)
          .min(b - (right - k) * 40)
        if marks[k].start_ms != at {
          changed += 1
        }
        marks[k] = { ..marks[k], start_ms: at, }
        previous = at
      }
    }
    // A weak unit can begin during a break even when there was no crowding.
    // Look only inside its original interval. Move to sustained new energy,
    // leaving the previous onset, the next boundary and the lyric text intact.
    if !force && audio is Some(w) {
      for k in 1..<marks.length() {
        let a = c.marks[k].start_ms
        let b = c.unit_end(k)
        if affected.contains((i, k)) &&
          marks[k].start_ms == a &&
          b - a >= 350 &&
          b / 10 <= w.energy.length() &&
          review_activity(w.energy, a, b) is Some((onset, tail)) &&
          onset - a >= 250 &&
          tail - onset >= 80 &&
          onset <= b - 80 &&
          onset - marks[k - 1].start_ms >= 40 {
          marks[k] = { ..marks[k], start_ms: onset, }
          changed += 1
        }
      }
    }
    cues[i] = { ..c, marks, }
  }
  ({ ..self, cues, }, changed)
}

///|
pub fn Project::same_timing(
  self : Project,
  other : Project,
  row : Int32,
) -> Bool {
  guard self.cues.get(row) is Some(a) &&
    other.cues.get(row) is Some(b) &&
    a.start_ms == b.start_ms &&
    a.end_ms == b.end_ms &&
    a.marks.length() == b.marks.length() else {
    return false
  }
  for i, m in a.marks {
    if m.start_ms != b.marks[i].start_ms {
      return false
    }
  }
  true
}
