///|
/// Available and suggested absolute audio bounds. Both intervals are
/// half-open; the selected row numbers, in contrast, are inclusive.
pub struct RealignBounds {
  min_ms : Int32
  max_ms : Int32
  start_ms : Int32
  end_ms : Int32
}

///|
pub(all) enum RealignError {
  Range(String)
  Alignment(PlainError)
}

///|
/// Keep an immutable source and a private, relative-time alignment job.
/// Replacing only the selected rows preserves the user's other timings.
struct RealignPlan {
  source : Project
  first : Int32
  last : Int32
  origin : Int32
  relative : PlainPlan
}

///|
/// A long earlier line may extend beyond the immediate previous line.
/// Never let such a line overlap newly generated timings. Parallel
/// lyrics cannot be fed to a single monotone speech path.
pub fn Project::realign_bounds(
  self : Project,
  first : Int32,
  last : Int32,
  duration_ms : Int32,
) -> Result[RealignBounds, String] {
  let cues = self.cues
  guard first >= 0 && first <= last && last < cues.length() else {
    return Err("invalid_rows")
  }
  let after = last + 1
  for i in first.max(1)..<(after + 1).min(cues.length()) {
    if cues[i].start_ms == cues[i - 1].start_ms {
      return Err("simultaneous")
    }
  }
  let mut min_ms = 0
  for i in 0..<first {
    min_ms = min_ms.max(self.stops.get(i).unwrap_or(cues[i].end_ms))
  }
  let next_ms = if after < cues.length() {
    duration_ms.min(cues[after].start_ms)
  } else {
    duration_ms
  }
  let max_ms = next_ms.min(self.stops.get(last).unwrap_or(next_ms))
  // One convolutional receptive field needs 400 samples at 16 kHz.
  guard max_ms >= 25 && min_ms <= max_ms - 25 else { return Err("no_room") }
  let start_ms = cues[first].start_ms.max(min_ms)
  let end_ms = cues[last].end_ms.min(max_ms)
  if end_ms - start_ms >= 25 {
    Ok({ min_ms, max_ms, start_ms, end_ms, })
  } else {
    // A misplaced row may be entirely outside the recording. Suggest
    // the nearest valid interval, preserving its length where possible.
    let span = (cues[last].end_ms - cues[first].start_ms)
      .max(25)
      .min(max_ms - min_ms)
    let start_ms = start_ms.min(max_ms - span)
    Ok({ min_ms, max_ms, start_ms, end_ms: start_ms + span, })
  }
}

///|
/// Plain errors use one-based source line numbers. Nonlocalized audio
/// errors use zero and must not point at a row preceding the selection.
fn realign_failure(first : Int32, error : PlainError) -> RealignError {
  Alignment(
    match error {
      TimeTag(n) => TimeTag(first + n)
      Unreadable(n) => Unreadable(first + n)
      Insufficient(n) if n > 0 => Insufficient(first + n)
      _ => error
    },
  )
}

///|
/// Validate the entire selection before sending any samples to the model.
/// Only the selected interval is subject to the whole-song inference cap.
pub fn Project::plan_realign(
  self : Project,
  first : Int32,
  last : Int32,
  start_ms : Int32,
  end_ms : Int32,
  duration_ms : Int32,
  words : Map[String, String],
  singing~ : Bool = true,
  notes~ : @reading.Notes = @reading.empty_notes(),
) -> Result[RealignPlan, RealignError] {
  if notes.locked.any(i => i >= first && i <= last) {
    return Err(Range("locked"))
  }
  let bounds = match self.realign_bounds(first, last, duration_ms) {
    Err(reason) => return Err(Range(reason))
    Ok(bounds) => bounds
  }
  for i in first..<last {
    if self.stops.contains(i) {
      return Err(Range("rest"))
    }
  }
  guard start_ms >= bounds.min_ms &&
    end_ms <= bounds.max_ms &&
    end_ms > start_ms &&
    end_ms - start_ms >= 25 else {
    return Err(Range("invalid_window"))
  }
  let lines = []
  let mut size = 0
  for i in first..<=last {
    let text = self.cues[i].text
    if text.length() > 65536 - size {
      return Err(Alignment(TooLarge))
    }
    if text.trim(chars=" \t\r　\u{FEFF}").is_empty() ||
      text.contains_char('\n') {
      return Err(Range("changed_text"))
    }
    lines.push(text)
    size += text.length() + 1
  }
  let relative = match
    plan_plain(
      lines.join("\n"),
      end_ms - start_ms,
      words,
      singing~,
      notes~,
      first_row=first,
      partial=false,
    ) {
    Err(error) => return Err(realign_failure(first, error))
    Ok(job) => job
  }
  Ok({ source: self, first, last, origin: start_ms, relative, })
}

///|
/// Return the same zero-based project coordinates as Project::review.
pub fn RealignPlan::weak_marks(self : RealignPlan) -> Array[(Int32, Int32)] {
  self.relative.weak_marks().map(p => (self.first + p.0, p.1))
}

///|
pub fn RealignPlan::next_window(self : RealignPlan) -> PlainWindow? {
  self.relative
  .next_window()
  .map(w => {
    ..w,
    start_ms: w.start_ms + self.origin,
    end_ms: w.end_ms + self.origin,
  })
}

///|
pub fn RealignPlan::push_window(
  self : RealignPlan,
  logits : FixedArray[Float]?,
) -> Result[Unit, PlainError] {
  self.relative.push_window(logits)
}

///|
/// Untimed text input trims whitespace. Enhanced LRC can include it
/// inside its first/last mark, so restore that whitespace exactly.
fn retain_surface(cue : @timeline.Cue, source : String) -> @timeline.Cue? {
  if cue.text == source {
    return Some(cue)
  }
  let trimmed = source.trim_start(chars=" \t\r　\u{FEFF}")
  guard trimmed.trim_end(chars=" \t\r　\u{FEFF}").to_owned() == cue.text &&
    !cue.marks.is_empty() else {
    return None
  }
  let left = source.length() - trimmed.length()
  let right = left + cue.text.length()
  let marks = cue.marks.copy()
  let last = marks.length() - 1
  marks[0] = { ..marks[0], text: source[:left].to_owned() + marks[0].text, }
  marks[last] = {
    ..marks[last],
    text: marks[last].text + source[right:].to_owned(),
  }
  Some({ ..cue, text: source, marks, })
}

///|
/// Return a new track only after every row passed acoustic and text
/// validation. No partial results become visible on failure or cancellation.
pub fn RealignPlan::finish(self : RealignPlan) -> Result[Project, RealignError] {
  let relative = match self.relative.finish() {
    Err(error) => return Err(realign_failure(self.first, error))
    Ok(song) => song
  }
  guard relative.cues.length() == self.last - self.first + 1 else {
    return Err(Range("changed_text"))
  }
  guard relative.shift(self.origin) is Some(absolute) else {
    return Err(Range("invalid_window"))
  }
  let cues = self.source.cues.copy()
  let first = self.first
  for j, updated in absolute.cues {
    let i = first + j
    guard retain_surface(updated, cues[i].text) is Some(cue) else {
      return Err(Range("changed_text"))
    }
    cues[i] = cue
  }
  // An unmarked LRC row has an implicit end at the next anchor or the
  // four-second cap. Preserve an anchor that such a row depends on, so
  // the rest of the project also survives export and re-import.
  let anchor = self.source.cues[first].start_ms
  for i in 0..<first {
    let previous = cues[i]
    if previous.marks.is_empty() &&
      previous.end_ms == anchor &&
      previous.end_ms - previous.start_ms < 4000 &&
      cues[first].start_ms > anchor {
      cues[first] = { ..cues[first], start_ms: anchor, }
      break
    }
  }
  Ok({ ..self.source, cues, })
}
