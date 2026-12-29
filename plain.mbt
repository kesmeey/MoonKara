///|
pub(all) enum PlainError {
  NoLyrics
  TimeTag(Int32)
  Unreadable(Int32)
  Insufficient(Int32)
  TooLarge
  InvalidFrames
}

///|
/// Never silently turn a malformed LRC into an untimed song.
pub fn looks_untimed(text : String) -> Bool {
  !text.trim().is_empty() &&
  !text.contains_char('[') &&
  !text.contains_char('<')
}

///|
fn untimed_lines(text : String) -> Result[Array[(Int32, String)], PlainError] {
  guard text.length() <= 65536 else { return Err(TooLarge) }
  let lines = []
  for i, raw in text.split("\n") {
    let s = raw.trim(chars=" \t\r　\u{FEFF}")
    if s.is_empty() {
      continue
    }
    if s.contains_char('[') || s.contains_char('<') {
      return Err(TimeTag(i + 1))
    }
    lines.push((i + 1, s.to_owned()))
  }
  if lines.is_empty() {
    Err(NoLyrics)
  } else {
    Ok(lines)
  }
}

///|
/// One inference request. Times include overlapping context, with a core
/// of 500 frames (10 s). A short final block joins the preceding block.
pub struct PlainWindow {
  start_ms : Int32
  end_ms : Int32
  skip : Int32
  keep : Int32
}

///|
/// A plan belongs to a single job. It never mutates the current project.
struct PlainPlan {
  lines : Array[(Int32, String)]
  phrases : Array[Phrase]
  targets : Array[Int32]
  duration : Int32
  frames : Int32
  width : Int32
  scores : Array[Array[Double]]
  partial : Bool
  mut weak : Array[(Int32, Int32)]
}

///|
/// Zero-based (row, unit) pairs from a successful finish. Do not expose
/// partial evidence from a failed or still running plan.
pub fn PlainPlan::weak_marks(self : PlainPlan) -> Array[(Int32, Int32)] {
  self.weak.copy()
}

///|
pub fn plan_plain(
  text : String,
  duration_ms : Int32,
  words : Map[String, String],
  singing~ : Bool = true,
  notes~ : @reading.Notes = @reading.empty_notes(),
  first_row~ : Int32 = 0,
  partial~ : Bool = true,
) -> Result[PlainPlan, PlainError] {
  let lines = match untimed_lines(text) {
    Ok(rows) => rows
    Err(err) => return Err(err)
  }
  guard duration_ms >= 25 else { return Err(Insufficient(0)) }
  guard duration_ms <= 600000 else { return Err(TooLarge) }
  let frames = 1 + (duration_ms - 25) / 20
  let phrases = []
  let targets = []
  let mut needed = 0
  let input_rows = text.split("\n").to_array()
  let mut unknown = None
  for pair in lines {
    let (row, line) = pair
    let index = first_row + phrases.length()
    let raw = input_rows[row - 1]
    let left = raw.length() - raw.trim_start(chars=" \t\r　\u{FEFF}").length()
    let pins = notes.on_line(index).map(p => { ..p, at: p.at - left, })
    guard phrase(line, words, singing, pins~) is Ok(p) else {
      if !partial {
        return Err(Unreadable(row))
      }
      if unknown is None {
        unknown = Some(row)
      }
      phrases.push({ ids: [], offsets: [], pieces: [], })
      continue
    }
    for token in p.ids {
      // Repeated labels require a blank even across a line break.
      needed += if targets.last() == Some(token) { 2 } else { 1 }
      if needed > frames {
        return Err(Insufficient(row))
      }
      targets.push(token)
    }
    phrases.push(p)
  }
  if targets.is_empty() {
    return Err(Unreadable(unknown.unwrap_or(1)))
  }
  guard 2 * targets.length() + 1 <= @ctc.MAX_CELLS / frames else {
    return Err(TooLarge)
  }
  Ok({
    lines,
    phrases,
    targets,
    duration: duration_ms,
    frames,
    width: if singing {
      32
    } else {
      85
    },
    partial,
    scores: [],
    weak: [],
  })
}

///|
pub fn PlainPlan::next_window(self : PlainPlan) -> PlainWindow? {
  let first = self.scores.length()
  let left = self.frames - first
  if left <= 0 {
    return None
  }
  let skip = first.min(50)
  let keep = if left <= 600 { left } else { 500 }
  let start_ms = (first - skip) * 20
  let end_ms = ((first + keep) * 20 + 1000).min(self.duration)
  Some({ start_ms, end_ms, skip, keep, })
}

///|
/// Submit one full inference result, or None for a silent audio window.
/// Keep silent frames on the time axis, forbidding any sung label there.
pub fn PlainPlan::push_window(
  self : PlainPlan,
  logits : FixedArray[Float]?,
) -> Result[Unit, PlainError] {
  guard self.next_window() is Some(w) else { return Err(InvalidFrames) }
  let blank = Array::make(self.width, @double.neg_infinity)
  blank[0] = 0.0
  if logits is Some(values) {
    // The WAV duration rounds up to the nearest ms. At the very end
    // this may predict one extra 25 ms receptive field.
    let expected = (w.end_ms - w.start_ms - 25) / 20 + 1
    let count = values.length() / self.width
    guard values.length() % self.width == 0 &&
      count > 0 &&
      (
        count == expected ||
        (
          w.end_ms == self.duration &&
          (w.end_ms - w.start_ms - 25) % 20 == 0 &&
          count + 1 == expected
        )
      ) else {
      return Err(InvalidFrames)
    }
    for i in w.skip..<(w.skip + w.keep) {
      self.scores.push(
        if i < count {
          emission(values, i, self.width)
        } else {
          blank
        },
      )
    }
  } else {
    for _ in 0..<w.keep {
      self.scores.push(blank)
    }
  }
  Ok(())
}

///|
/// NextFire's winning frame for a voiceless consonant can come after
/// audible friction or closure. Return up to two frames of that lead-in
/// to the consonant, but only across an actual gap in the forced path.
/// Never borrow frames from a previous target or a skipped silent window.
fn PlainPlan::onset(
  self : PlainPlan,
  spans : Array[@ctc.Span],
  i : Int32,
) -> Int32 {
  let frame = spans[i].start_frame
  let center = frame * 20 + 12
  // NextFire Latin labels c, f, h, k, p, s, t. Kaiwa predicts whole kana.
  guard self.width == 32 &&
    self.targets[i] is (3 | 6 | 8 | 11 | 16 | 19 | 20) &&
    frame >= 4 &&
    (i == 0 || frame - spans[i - 1].end_frame >= 4) else {
    return center
  }
  for t in (frame - 2)..<frame {
    if self.scores[t][self.targets[i]].is_neg_inf() {
      return center
    }
  }
  center - 40
}

///|
/// Solve one global path, allowing a lyric line to cross any chunk seam.
/// Whole-song drafts retain unsupported rows for review. Selection plans
/// remain transactional because they replace existing hand-timed material.
pub fn PlainPlan::finish(self : PlainPlan) -> Result[Project, PlainError] {
  guard self.scores.length() == self.frames else { return Err(InvalidFrames) }
  let spans = match @ctc.align(self.scores, self.targets, 0) {
    Ok(spans) => spans
    Err("no_path") => return Err(Insufficient(0))
    Err(_) => return Err(InvalidFrames)
  }
  let n = self.lines.length()
  let anchors = Array::make(n + 1, -1)
  let starts = []
  let mut base = 0
  for i, p in self.phrases {
    starts.push(base)
    if !p.ids.is_empty() {
      anchors[i] = self.onset(spans, base)
    }
    base += p.ids.length()
  }
  anchors[n] = self.duration
  // Unreadable rows contribute no model tokens. Reserve their place
  // between actual phrase boundaries, never invent readings or word times.
  let mut next = n
  for i = n - 1; i >= 0; i = i - 1 {
    if anchors[i] < 0 {
      continue
    }
    let last = spans[starts[i] + self.phrases[i].ids.length() - 1].end_frame *
      20
    let release = last.min(anchors[next])
    let count = next - i - 1
    for j in 0..<count {
      anchors[i + 1 + j] = release +
        ((anchors[next] - release).to_int64() * j.to_int64() / count.to_int64()).to_int()
    }
    next = i
  }
  for i in 0..<next {
    anchors[i] = (anchors[next].to_int64() * i.to_int64() / next.to_int64()).to_int()
  }
  let cues : Array[@timeline.Cue] = []
  let weak = []
  let mut successful = 0
  let mut first_bad = 0
  for i, p in self.phrases {
    let (row, text) = self.lines[i]
    let base = starts[i]
    let limit = anchors[i + 1]
    let begin = anchors[i]
    let previous = if i == 0 { 0 } else { cues[i - 1].end_ms }
    if !p.ids.is_empty() && supported(self.scores, p.ids, spans, offset=base) {
      let uncertain = weak_units(self.scores, p.ids, spans, p.offsets, base~)
      let marks : Array[@timeline.Mark] = p.pieces.mapi((j, piece) => {
        start_ms: self.onset(spans, base + p.offsets[j]),
        text: piece,
      })
      let tail = spans[base + p.ids.length() - 1].end_frame * 20 + 100
      let end_ms = tail.min(limit)
      let start_ms = (begin - 160).max(previous)
      if fit_marks(marks, start_ms, end_ms, uncertain) {
        for unit in uncertain {
          weak.push((i, unit))
        }
        cues.push({ start_ms, end_ms, marks, text, })
        successful += 1
        continue
      }
    }
    if !self.partial {
      return Err(Insufficient(row))
    }
    if first_bad == 0 {
      first_bad = row
    }
    let at = begin.min(self.duration - 1).max(0)
    cues.push({
      start_ms: at,
      end_ms: (at + 4000).min(limit).max(at + 1),
      marks: [],
      text,
    })
  }
  guard successful > 0 else { return Err(Insufficient(first_bad)) }
  // Match ordinary LRC scheduling so save/import does not change a
  // pending row's display window or count it as an aligned unit.
  let stops : Map[Int32, Int32] = Map([])
  for i, c in cues {
    if !c.marks.is_empty() {
      continue
    }
    let mut stop = self.duration
    for j in (i + 1)..<n {
      if cues[j].start_ms > c.start_ms {
        stop = cues[j].start_ms
        break
      }
    }
    let end_ms = stop.min(c.start_ms + 4000)
    if stop == self.duration && end_ms < c.start_ms + 4000 {
      stops[i] = end_ms
    }
    cues[i] = { ..c, end_ms, }
  }
  self.weak = weak
  Ok({ cues, stops, })
}

///|
/// Lightweight alternative for a clean recording. Approximate global
/// boundaries from acoustic activity, then trim long inter-line rests.
pub fn draft_plain(
  text : String,
  audio : @audio.Envelope,
) -> Result[Project, PlainError] {
  let lines = match untimed_lines(text) {
    Ok(rows) => rows
    Err(err) => return Err(err)
  }
  let units = []
  let mut count = 0
  for pair in lines {
    let pieces = @units.split(pair.1)
    guard !pieces.is_empty() else { return Err(Unreadable(pair.0)) }
    count += pieces.length()
    units.push(pieces)
  }
  guard @audio.estimate(audio, 0, audio.duration_ms, count) is Some(cuts) else {
    return Err(Insufficient(0))
  }
  let mut offset = 0
  let cues : Array[@timeline.Cue] = []
  for i, pieces in units {
    let (row, text) = lines[i]
    let stop = offset + pieces.length()
    guard @audio.estimate(audio, cuts[offset], cuts[stop], 1) is Some(bounds) else {
      return Err(Insufficient(row))
    }
    let start_ms = bounds[0].min(cuts[offset + 1] - 40)
    let end_ms = bounds[1].max(cuts[stop - 1] + 40)
    let marks : Array[@timeline.Mark] = pieces.mapi((j, piece) => {
      start_ms: if j == 0 {
        start_ms
      } else {
        cuts[offset + j]
      },
      text: piece,
    })
    cues.push({ start_ms, end_ms, marks, text, })
    offset = stop
  }
  Ok({ cues, stops: Map([]), })
}
