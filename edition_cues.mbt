///|
/// Build a portable project only if serializing it as enhanced LRC preserves
/// every cue, unit and explicit stop, including stops shared by tied rows.
pub fn from_cues(
  cues : Array[@timeline.Cue],
  stops : Map[Int32, Int32],
) -> Project? {
  let song : Project = { cues, stops, }
  guard !cues.is_empty() && song.safe_edit() else { return None }
  for row, stop in stops {
    guard cues.get(row) is Some(c) &&
      stop >= c.end_ms &&
      (
        row + 1 == cues.length() ||
        (if cues[row + 1].start_ms == c.start_ms {
          stops.get(row + 1) == Some(stop)
        } else {
          cues[row + 1].start_ms >= stop
        })
      ) &&
      (
        row == 0 ||
        cues[row - 1].start_ms != c.start_ms ||
        stops.get(row - 1) == Some(stop)
      ) else {
      return None
    }
  }
  Some(song)
}
