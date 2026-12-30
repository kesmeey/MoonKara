///|
/// A reviewable suggestion, never an edit. at is a UTF-16 offset into the
/// original line, before trimming whitespace from the two resulting texts.
#derive(ToJson)
pub(all) struct PauseSplit {
  row : Int32
  at : Int32
  left_end_ms : Int32
  right_start_ms : Int32
  gap_ms : Int32
}

///|
priv struct BreakPoint {
  at : Int32
  index : Int32
  priority : Int32
  mark : Int32?
}

///|
/// An onset is usable only at a full display unit boundary. This also
/// protects a Latin word split into multiple manually timed syllables.
fn pause_points(
  cue : @timeline.Cue,
  units : Array[String],
  pins : Array[@reading.Pin],
) -> Array[BreakPoint] {
  let timed : Map[Int32, Int32] = Map([])
  let mut cursor = 0
  for j, m in cue.marks {
    if j > 0 {
      timed[cursor] = j
    }
    cursor += m.text.length()
  }
  let mut prefer_words = false
  let points = []
  cursor = 0
  let n = units.length()
  for i in 1..<n {
    let part = units[i - 1]
    cursor += part.length()
    let left = part.trim_end(chars=" \t　")
    let space = left.length() < part.length()
    let punctuation = left.to_owned().to_array().last() is Some(c) &&
      "、。，,！？!?…；;：:」』".contains_char(c)
    if space || punctuation {
      prefer_words = true
    }
    guard i >= 2 && n - i >= 2 && i * 5 >= n && (n - i) * 5 >= n else {
      continue
    }
    let trimmed = cursor - (part.length() - left.length())
    let at = if space && !timed.contains(cursor) && timed.contains(trimmed) {
      trimmed
    } else {
      cursor
    }
    let mark = timed.get(at)
    if !cue.marks.is_empty() && mark is None {
      continue
    }
    if pins.any(p => p.at < cursor && p.at + p.word.length() > trimmed) {
      continue
    }
    let priority = if space || punctuation {
      2
    } else {
      guard part.to_array().last() is Some(c) &&
        units[i].get_char(0) is Some(next) &&
        !"っッー-".contains_char(c) &&
        !"ゃゅょぁぃぅぇぉャュョァィゥェォーっッ-".contains_char(
          next,
        ) else {
        continue
      }
      if "はへがをによでとらもね".contains_char(c) {
        1
      } else {
        0
      }
    }
    points.push({ at, index: i, mark, priority, })
  }
  if prefer_words && cue.marks.is_empty() {
    points.filter(p => p.priority == 2)
  } else {
    points
  }
}

///|
fn pause_in_row(
  cue : @timeline.Cue,
  row : Int32,
  stop : Int32,
  energy : Array[Double],
  pins : Array[@reading.Pin],
) -> PauseSplit? {
  let start = if cue.marks.get(0) is Some(m) {
    m.start_ms
  } else {
    cue.start_ms
  }
  guard stop > start && stop - start >= 1800 else { return None }
  let units = @units.split(cue.text)
  guard units.length() >= 4 &&
    (units.length() >= 6 || cue.text.char_length() >= 10) else {
    return None
  }
  let points = pause_points(cue, units, pins)
  guard !points.is_empty() else { return None }
  // 10 ms RMS bins. A clipped transient should neither set the gate nor
  // divide a single pause in two. Ignore isolated spikes and brief dips.
  let first = start / 10
  let n = stop / 10 - first
  let levels = Array::makei(n, i => energy[first + i])
  guard levels.all(e => e >= 0.0 && e <= 1.0) else { return None }
  levels.sort()
  let reference = levels[n - n / 10]
  guard reference >= 0.005 else { return None }
  let gate = (reference * 0.07).max(0.002)
  let mass = [0]
  for i in 0..<n {
    let mut votes = 0
    for j in (i - 2).max(0)..<(i + 3).min(n) {
      if energy[first + j] >= gate {
        votes += 1
      }
    }
    mass.push(mass[i] + (if votes >= 3 { 1 } else { 0 }))
  }
  let total = mass[n]
  let mut best = None
  let mut quality = -1
  let mut i = 0
  while i < n {
    let begin = i
    while i < n && mass[i] == mass[i + 1] {
      i += 1
    }
    let finish = i
    i += 1
    let left = mass[begin]
    let right = total - left
    guard finish - begin >= 45 &&
      left >= 45 &&
      right >= 45 &&
      left - mass[(begin - 65).max(0)] >= 25 &&
      mass[(finish + 65).min(n)] - left >= 25 else {
      continue
    }
    let end = (first + begin) * 10
    let onset = (first + finish) * 10
    for p in points {
      let mut restart = onset
      let error = if p.mark is Some(j) {
        let marked = cue.marks[j].start_ms
        guard (marked - onset).abs() <= 220 &&
          end - cue.marks[j - 1].start_ms >= MIN_DRAG_MS else {
          continue
        }
        restart = marked.min(onset)
        (marked - onset).abs()
      } else {
        // Use sung time rather than total elapsed time to place a rest
        // in plain lyrics. Reject strong mismatches instead of guessing.
        let deviation = (1000 * left / total - 1000 * p.index / units.length()).abs()
        guard deviation <= (if p.priority == 2 { 185 } else { 80 }) else {
          continue
        }
        deviation * 2
      }
      let gap = restart - end
      guard gap >= 450 else { continue }
      let score = gap.min(2000) + 160 * p.priority - error
      if score > quality {
        quality = score
        best = Some({
          row,
          at: p.at,
          left_end_ms: end,
          right_start_ms: restart,
          gap_ms: gap,
        })
      }
    }
  }
  best
}

///|
/// Suggest at most one sustained internal rest per unlocked line. For
/// plain lyrics look beyond the four-second display cap, as in alignment.
pub fn Project::pause_splits(
  self : Project,
  vocal : @audio.Envelope,
  notes~ : @reading.Notes = @reading.empty_notes(),
) -> Array[PauseSplit] {
  guard vocal.duration_ms > 0 &&
    vocal.energy.length() == (vocal.duration_ms - 1) / 10 + 1 else {
    return []
  }
  let result = []
  for row, cue in self.cues {
    guard !notes.locked.contains(row) &&
      !(row > 0 && self.cues[row - 1].start_ms == cue.start_ms) &&
      !(row + 1 < self.cues.length() &&
      self.cues[row + 1].start_ms == cue.start_ms) &&
      self.window_end(row) is Some(limit) else {
      continue
    }
    let end = if cue.marks.is_empty() { limit } else { cue.end_ms.min(limit) }
    if pause_in_row(
        cue,
        row,
        end.min(vocal.duration_ms),
        vocal.energy,
        notes.on_line(row),
      )
      is Some(suggestion) {
      result.push(suggestion)
    }
  }
  result
}
