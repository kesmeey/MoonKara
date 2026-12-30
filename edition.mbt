///|
/// A matched performance of a line. Times were measured in the new
/// recording, including for a reprise. Scores are not probabilities.
pub struct Placement {
  row : Int32
  cue : @timeline.Cue
  weak : Array[Int32]
  score : Int32
  reprise : Bool
  partial_reading : Bool
}

///|
pub struct Edition {
  placements : Array[Placement]
  peaks : Array[Int32]
}

///|
/// Only the frame accumulator is shared with straight-through alignment.
/// A performance may omit entire verses and sing a chorus multiple times.
struct EditionPlan {
  source : Project
  phrases : Array[Phrase?]
  missing : Array[Array[Int32]]
  notes : @reading.Notes
  buffer : PlainPlan
}

///|
pub fn Project::plan_edition(
  self : Project,
  duration_ms : Int32,
  words : Map[String, String],
  notes~ : @reading.Notes = @reading.empty_notes(),
) -> Result[EditionPlan, PlainError] {
  guard duration_ms >= 25 else { return Err(Insufficient(0)) }
  guard duration_ms <= 600000 && self.cues.length() <= 1000 else {
    return Err(TooLarge)
  }
  let frames = 1 + (duration_ms - 25) / 20
  let mut length = 0
  let phrases = []
  let missing = []
  for i, c in self.cues {
    if c.text.length() > 4096 {
      return Err(TooLarge)
    }
    let unresolved = []
    missing.push(unresolved)
    match
      phrase(
        c.text,
        words,
        true,
        pins=notes.on_line(i),
        unresolved=Some(unresolved),
      ) {
      Ok(p) if p.ids.length() <= 320 &&
        !notes.locked.contains(i) &&
        (
          unresolved.is_empty() ||
          (p.ids.length() >= 14 && unresolved.length() * 2 <= p.pieces.length())
        ) => {
        phrases.push(Some(p))
        length += p.ids.length()
      }
      _ => phrases.push(None)
    }
  }
  guard length <= 32000 else { return Err(TooLarge) }
  let buffer : PlainPlan = {
    lines: [],
    phrases: [],
    targets: [],
    duration: duration_ms,
    frames,
    width: 32,
    scores: [],
    partial: true,
    weak: [],
  }
  Ok({ source: self, phrases, missing, notes, buffer, })
}

///|
pub fn EditionPlan::next_window(self : EditionPlan) -> PlainWindow? {
  self.buffer.next_window()
}

///|
pub fn EditionPlan::push_window(
  self : EditionPlan,
  logits : FixedArray[Float]?,
) -> Result[Unit, PlainError] {
  self.buffer.push_window(logits)
}

///|
priv struct Occurrence {
  first : Int32
  last : Int32
  similarity : Int32
}

///|
/// Semi-global edit distance against collapsed CTC winners. Prefix/suffix
/// cost is zero, internal insertions and omissions are not free. Carry the
/// start of each path so memory depends only on the length of the line.
fn occurrences(
  ids : Array[Int32],
  letters : Array[Int32],
  frames : Array[Int32],
) -> Array[Occurrence] {
  let n = ids.length()
  if n < 4 {
    return []
  }
  let limit = if n < 8 { n / 6 } else if n < 14 { n / 3 } else { n * 46 / 100 }
  let dist = Array::makei(n + 1, i => i)
  let origin = Array::make(n + 1, 0)
  let hits : Array[Occurrence] = []
  for j, label in letters {
    let mut diag = 0
    let mut start = j
    origin[0] = j + 1
    for k in 1..<=n {
      let old = dist[k]
      let before = origin[k]
      let mut cost = diag + (if ids[k - 1] == label { 0 } else { 1 })
      let mut from = start
      if old + 1 < cost {
        cost = old + 1
        from = before
      }
      if dist[k - 1] + 1 < cost {
        cost = dist[k - 1] + 1
        from = origin[k - 1]
      }
      dist[k] = cost
      origin[k] = from
      diag = old
      start = before
    }
    if dist[n] > limit || origin[n] > j {
      continue
    }
    // A stray utterance on the far side of a long break must not
    // anchor an otherwise convincing phrase several seconds too early.
    let mut a = origin[n]
    let mut b = j
    for i in (origin[n] + 1)..<=j {
      if frames[i] - frames[i - 1] >= 125 {
        if (i - origin[n]) * 5 <= n {
          a = i
        }
        if (j - i + 1) * 5 <= n {
          b = i - 1
        }
      }
    }
    if a >= b {
      continue
    }
    let first = frames[a]
    let last = frames[b]
    if last - first > 1000 {
      continue
    }
    let hit : Occurrence = { first, last, similarity: 100 - 100 * dist[n] / n, }
    if hits.last() is Some(prev) && prev.last >= first {
      if hit.similarity > prev.similarity ||
        (
          hit.similarity == prev.similarity &&
          label == ids[n - 1] &&
          letters[origin[n]] == ids[0]
        ) {
        hits[hits.length() - 1] = hit
      }
    } else {
      hits.push(hit)
    }
  }
  hits
}

///|
fn EditionPlan::measure(
  self : EditionPlan,
  row : Int32,
  p : Phrase,
  hit : Occurrence,
) -> Placement? {
  let begin = (hit.first - 10).max(0)
  let end = (hit.last + 12).min(self.buffer.frames)
  let scores = self.buffer.scores[begin:end].to_owned()
  guard @ctc.align(scores, p.ids, 0) is Ok(spans) else { return None }
  let confidence = target_hits(scores, p.ids, spans, 0, 0, p.ids.length()) *
    100 /
    p.ids.length()
  guard confidence >= 50 else { return None }
  let weak = weak_units(scores, p.ids, spans, p.offsets)
  for unit in self.missing[row] {
    if !weak.contains(unit) {
      weak.push(unit)
    }
  }
  let marks : Array[@timeline.Mark] = p.pieces.mapi((i, text) => {
    start_ms: (begin + spans[p.offsets[i]].start_frame) * 20 + 12,
    text,
  })
  let start_ms = (marks[0].start_ms - 100).max(0)
  let end_ms = ((begin + spans[spans.length() - 1].end_frame) * 20 + 130).min(
    self.buffer.duration,
  )
  guard fit_marks(marks, start_ms, end_ms, weak) else { return None }
  let cue : @timeline.Cue = {
    start_ms,
    end_ms,
    marks,
    text: self.source.cues[row].text,
  }
  guard !self.notes.locked.any(i => {
    self.source.cues.get(i) is Some(c) &&
    c.end_ms > start_ms &&
    c.start_ms < end_ms
  }) else {
    return None
  }
  Some({
    row,
    cue,
    weak,
    score: (confidence + hit.similarity) / 2,
    reprise: false,
    partial_reading: !self.missing[row].is_empty(),
  })
}

///|
/// Two measured phrases may share part of their inference margins, but
/// never sacrifice the minimum duration of the last repaired unit.
fn can_precede(a : Placement, b : Placement) -> Bool {
  if a.cue.end_ms <= b.cue.start_ms {
    return true
  }
  let onset = b.cue.marks[0].start_ms
  let last = a.cue.marks[a.cue.marks.length() - 1].start_ms
  a.cue.end_ms <= onset + 100 && onset - last >= MIN_DRAG_MS
}

///|
fn overlaps(a : Placement, b : Placement) -> Bool {
  !can_precede(a, b) && !can_precede(b, a)
}

///|
/// Find a maximum-weight ordered subset. Timestamps are a weak prior,
/// never a fixed search radius. A repeated chorus must not displace the
/// following verse or reuse the same acoustic interval twice.
fn EditionPlan::select(
  self : EditionPlan,
  choices : Array[Placement],
) -> Array[Placement] {
  if choices.is_empty() {
    return []
  }
  let back = Array::make(choices.length(), -1)
  let value = Array::make(choices.length(), 0)
  let mut best = 0
  for j, c in choices {
    let offset = c.cue.start_ms - self.source.cues[c.row].start_ms
    let mut total = 0
    for i in 0..<j {
      let a = choices[i]
      if a.row >= c.row || !can_precede(a, c) {
        continue
      }
      let prev = a.cue.start_ms - self.source.cues[a.row].start_ms
      let benefit = value[i] - ((offset - prev).abs() / 1000).min(12)
      if benefit > total {
        total = benefit
        back[j] = i
      }
    }
    value[j] = total + c.score - (offset.abs() / 1500).min(22)
    if value[j] > value[best] {
      best = j
    }
  }
  let selected = []
  while best >= 0 {
    selected.push(choices[best])
    best = back[best]
  }
  let ranked = choices.copy()
  ranked.sort_by((a, b) => b.score.compare(a.score))
  for c in ranked {
    guard c.score >= 74 &&
      self.phrases[c.row] is Some(p) &&
      p.ids.length() >= 12 &&
      selected.any(a => a.row == c.row) &&
      !selected.any(a => overlaps(a, c)) else {
      continue
    }
    selected.push({ ..c, reprise: true, })
  }
  // Include reprises before clipping margins. At the start of a track
  // the lead-ins can both be zero, so use the actual sung onset to order.
  selected.sort_by((a, b) => {
    a.cue.marks[0].start_ms.compare(b.cue.marks[0].start_ms)
  })
  for i in 1..<selected.length() {
    let a = selected[i - 1]
    let b = selected[i]
    if a.cue.end_ms <= b.cue.start_ms {
      continue
    }
    let border = b.cue.marks[0].start_ms.min(a.cue.end_ms)
    selected[i - 1] = { ..a, cue: { ..a.cue, end_ms: border, }, }
    selected[i] = { ..b, cue: { ..b.cue, start_ms: border, }, }
  }
  selected
}

///|
pub fn EditionPlan::finish(self : EditionPlan) -> Result[Edition, PlainError] {
  guard self.next_window() is None else { return Err(InvalidFrames) }
  let letters = []
  let frames = []
  let mut last = 0
  for i, s in self.buffer.scores {
    let mut id = 0
    for k in 1..<s.length() {
      if s[k] > s[id] {
        id = k
      }
    }
    if id >= 1 && id <= 26 && last != id {
      letters.push(id)
      frames.push(i)
    }
    last = id
  }
  let choices = []
  let mut budget = 60000000
  for row, phrase in self.phrases {
    guard phrase is Some(p) else { continue }
    budget -= p.ids.length() * letters.length()
    if budget < 0 {
      return Err(TooLarge)
    }
    let hits = occurrences(p.ids, letters, frames)
    hits.sort_by((a, b) => b.similarity.compare(a.similarity))
    for j in 0..<hits.length().min(12) {
      if self.measure(row, p, hits[j]) is Some(c) {
        choices.push(c)
        if choices.length() > 3000 {
          return Err(TooLarge)
        }
      }
    }
  }
  Ok({ placements: self.select(choices), peaks: frames.map(f => f * 20 + 12), })
}
