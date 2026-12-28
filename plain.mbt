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
  for pair in lines {
    let (row, line) = pair
    let index = first_row + phrases.length()
    let raw = input_rows[row - 1]
    let left = raw.length() - raw.trim_start(chars=" \t\r　\u{FEFF}").length()
    let pins = notes.on_line(index).map(p => { ..p, at: p.at - left, })
    guard phrase(line, words, singing, pins~) is Ok(p) else {
      return Err(Unreadable(row))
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
/// No partial track escapes if even one line lacks acoustic support.
pub fn PlainPlan::finish(self : PlainPlan) -> Result[Project, PlainError] {
  guard self.scores.length() == self.frames else { return Err(InvalidFrames) }
  let spans = match @ctc.align(self.scores, self.targets, 0) {
    Ok(spans) => spans
    Err("no_path") => return Err(Insufficient(0))
    Err(_) => return Err(InvalidFrames)
  }
  let cues : Array[@timeline.Cue] = []
  let weak = []
  let mut base = 0
  for i, p in self.phrases {
    let (row, text) = self.lines[i]
    guard supported(self.scores, p.ids, spans, offset=base) else {
      return Err(Insufficient(row))
    }
    for unit in weak_units(self.scores, p.ids, spans, p.offsets, base~) {
      weak.push((i, unit))
    }
    let marks : Array[@timeline.Mark] = p.pieces.mapi((j, piece) => {
      start_ms: self.onset(spans, base + p.offsets[j]),
      text: piece,
    })
    base += p.ids.length()
    let tail = spans[base - 1].end_frame * 20 + 100
    let limit = if base < spans.length() {
      self.onset(spans, base)
    } else {
      self.duration
    }
    // A little lead-in gives the user room to move the first mark.
    let previous = if i == 0 { 0 } else { cues[i - 1].end_ms }
    let start_ms = (marks[0].start_ms - 160).max(previous)
    cues.push({ start_ms, end_ms: tail.min(limit), marks, text, })
  }
  self.weak = weak
  Ok({ cues, })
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
  Ok({ cues, })
}
