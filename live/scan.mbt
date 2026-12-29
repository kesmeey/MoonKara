///|
/// Compute on one signal and one immutable timeline. A word still being
/// sung is not a shout in a break. A plain line's four-second display
/// limit is not a measured release either. Use these bounds only for
/// classifying events, never as edits to the requested timing.
pub fn scan(
  signal : Bytes,
  song : @moonkara.Project,
  locked~ : Array[Int32] = [],
) -> (Array[Event], Array[@moonkara.TailSuggestion]) {
  let tails = song.suggest_tails(signal)
  let intervals = song.cues.copy()
  for i, c in song.cues {
    if c.marks.is_empty() &&
      !song.stops.contains(i) &&
      c.end_ms - c.start_ms == 4000 {
      if song.window_end(i) is Some(stop) {
        intervals[i] = { ..c, end_ms: stop, }
      }
    }
  }
  for t in tails {
    let c = intervals[t.row]
    intervals[t.row] = { ..c, end_ms: c.end_ms.max(t.end_ms), }
  }
  (detect(signal, intervals), tails.filter(t => !locked.contains(t.row)))
}
