///|
/// Retry a failed solo window with the neighbouring lyrics for context.
/// Keep inference to one 12 s window. Never cross a rest, a locked row
/// or simultaneous lines. If both sides do not fit, try each separately.
pub fn Project::live_context(
  self : Project,
  row : Int32,
  duration_ms : Int32,
  words : Map[String, String],
  notes~ : @reading.Notes = @reading.empty_notes(),
) -> RealignPlan? {
  guard self.cues.get(row) is Some(cue) && cue.marks.is_empty() else {
    return None
  }
  for (first, last) in [(row - 1, row + 1), (row - 1, row), (row, row + 1)] {
    guard first >= 0 && self.window_end(last) is Some(stop) else { continue }
    let start = self.cues[first].start_ms
    let end = duration_ms.min(stop)
    guard end > start && end - start <= 12000 else { continue }
    if self.plan_realign(first, last, start, end, duration_ms, words, notes~)
      is Ok(plan) {
      return Some(plan)
    }
  }
  None
}

///|
/// Only the failed line may be copied back. The context pass can adjust
/// line anchors, so reject intrusions and trim a trailing release margin
/// rather than moving the neighbouring lines.
pub fn RealignPlan::recover_live(self : RealignPlan, row : Int32) -> Candidate? {
  guard row >= self.first &&
    row <= self.last &&
    self.source.window_end(row) is Some(limit) &&
    self.source.cues[row].marks.is_empty() &&
    self.finish() is Ok(aligned) else {
    return None
  }
  let cue = aligned.cues[row]
  let start = self.source.cues[row].start_ms
  let weak = []
  for (index, unit) in self.weak_marks() {
    if index == row {
      weak.push(unit)
    }
  }
  // Context candidates are never entered in A/B scoring.
  let result : Candidate = {
    cue: { ..cue, start_ms: start, end_ms: cue.end_ms.min(limit), },
    weak,
    score: 0,
  }
  if result.valid() {
    Some(result)
  } else {
    None
  }
}
