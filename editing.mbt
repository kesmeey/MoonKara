///|
/// Shift the complete track once. Reject out-of-bounds changes atomically.
pub fn Project::shift(self : Project, delta_ms : Int32) -> Project? {
  let cues = []
  for cue in self.cues {
    guard delta_ms >= -cue.start_ms && delta_ms <= @int.MAX_VALUE - cue.end_ms else {
      return None
    }
    let marks = cue.marks.map(mark => {
      ..mark,
      start_ms: mark.start_ms + delta_ms,
    })
    cues.push({
      ..cue,
      start_ms: cue.start_ms + delta_ms,
      end_ms: cue.end_ms + delta_ms,
      marks,
    })
  }
  let stops : Map[Int32, Int32] = Map([])
  for row, stop in self.stops {
    guard delta_ms <= @int.MAX_VALUE - stop else { return None }
    stops[row] = stop + delta_ms
  }
  Some({ cues, stops, })
}

///|
/// Move an individual unit and its shared edges. Keep the source project
/// intact so an editor can undo changes without re-parsing a text export.
pub fn Project::retime(
  self : Project,
  row : Int32,
  unit : Int32,
  start_ms : Int32,
  end_ms : Int32,
) -> Project? {
  guard row >= 0 && row < self.cues.length() else { return None }
  let cue = self.cues[row]
  guard unit >= 0 &&
    unit < cue.marks.length() &&
    start_ms >= cue.start_ms &&
    start_ms < end_ms else {
    return None
  }
  if unit > 0 && start_ms <= cue.marks[unit - 1].start_ms {
    return None
  }
  let marks = cue.marks.copy()
  marks[unit] = { ..marks[unit], start_ms, }
  let line_end = if unit + 1 < marks.length() {
    guard end_ms < cue.unit_end(unit + 1) else { return None }
    marks[unit + 1] = { ..marks[unit + 1], start_ms: end_ms, }
    cue.end_ms
  } else {
    end_ms
  }
  let cues = self.cues.copy()
  cues[row] = { ..cue, end_ms: line_end, marks, }
  if self.stops.get(row) is Some(stop) && line_end > stop {
    return None
  }
  Some({ ..self, cues, })
}
