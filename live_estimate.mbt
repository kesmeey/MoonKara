///|
/// Last resort for an unlocked, untimed row when both live takes failed.
/// Callers must mark the result as estimated so a later retry can replace it.
pub fn Project::live_estimate(
  self : Project,
  row : Int32,
  signal : @audio.Envelope?,
) -> @timeline.Cue? {
  guard self.window_end(row) is Some(limit) else { return None }
  let cue = self.cues[row]
  guard cue.marks.is_empty() else { return None }
  let start = cue.start_ms
  let bound = cue.end_ms.min(limit)
  let stop = match signal {
    Some(audio) => bound.min(audio.duration_ms)
    None => bound
  }
  let units = @units.split(cue.text)
  let n = units.length()
  guard n > 0 && stop > start && n <= (stop - start) / MIN_DRAG_MS else {
    return None
  }
  // Use the same energy valleys as Project::draft. Sustained notes can
  // lack valleys but still have clear edges, so try the whole phrase next.
  let cuts = if signal is Some(audio) &&
    @audio.estimate(audio, start, stop, n) is Some(cuts) {
    cuts
  } else {
    let (begin, end) = if signal is Some(audio) &&
      @audio.estimate(audio, start, stop, 1) is Some(edges) &&
      n <= (edges[1] - edges[0]) / MIN_DRAG_MS {
      (edges[0], edges[1])
    } else {
      (start, stop)
    }
    // The 12-second window and minimum spacing bound the integer product.
    Array::makei(n + 1, i => begin + (end - begin) * i / n)
  }
  let marks : Array[@timeline.Mark] = units.mapi((i, text) => {
    start_ms: cuts[i],
    text,
  })
  let end_ms = if self.stops.contains(row) { stop } else { cuts[n] }
  Some({ ..cue, marks, end_ms, })
}
