///|
pub const MIN_DRAG_MS : Int32 = 40

///|
/// Edge 0 is the first unit's onset. Edge N is the end of the line.
/// A segment shorter than 40 ms on import can grow, but cannot shrink.
pub fn Project::edge_range(
  self : Project,
  row : Int32,
  edge : Int32,
) -> (Int32, Int32)? {
  guard row >= 0 && row < self.cues.length() else { return None }
  let cue = self.cues[row]
  let n = cue.marks.length()
  guard n > 0 && edge >= 0 && edge <= n else { return None }
  let at = if edge == n { cue.end_ms } else { cue.marks[edge].start_ms }
  let lo = if edge == 0 {
    cue.start_ms
  } else {
    let previous = cue.marks[edge - 1].start_ms
    previous + (at - previous).min(MIN_DRAG_MS)
  }
  let hi = if edge == n {
    self.stops.get(row).unwrap_or(@int.MAX_VALUE)
  } else {
    let next = cue.unit_end(edge)
    next - (next - at).min(MIN_DRAG_MS)
  }
  Some((lo, hi))
}

///|
/// Move a shared boundary without disturbing the two outer edges.
pub fn Project::drag_edge(
  self : Project,
  row : Int32,
  edge : Int32,
  requested : Int32,
) -> Project? {
  guard self.edge_range(row, edge) is Some((lo, hi)) else { return None }
  let at = requested.max(lo).min(hi)
  let cue = self.cues[row]
  if edge == cue.marks.length() {
    return self.retime(row, edge - 1, cue.marks[edge - 1].start_ms, at)
  }
  self.retime(row, edge, at, cue.unit_end(edge))
}

///|
/// Convert a plain line in one edit, after all onsets have been entered.
/// The caller retains the original project for undo.
pub fn Project::mark_by_taps(
  self : Project,
  row : Int32,
  starts : Array[Int32],
) -> Project? {
  guard row >= 0 && row < self.cues.length() else { return None }
  let cue = self.cues[row]
  guard cue.marks.is_empty() && !starts.is_empty() else { return None }
  let pieces = @units.split(cue.text)
  guard pieces.length() == starts.length() else { return None }
  let marks : Array[@timeline.Mark] = []
  for i, start_ms in starts {
    guard start_ms >= cue.start_ms && start_ms < cue.end_ms else { return None }
    if i > 0 && start_ms - starts[i - 1] < MIN_DRAG_MS {
      return None
    }
    marks.push({ start_ms, text: pieces[i], })
  }
  guard cue.end_ms - starts[starts.length() - 1] >= MIN_DRAG_MS else {
    return None
  }
  let cues = self.cues.copy()
  cues[row] = { ..cue, marks, }
  Some({ ..self, cues, })
}
