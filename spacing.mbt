///|
/// Keep CTC boundaries in their original window. A forward lower bound
/// and a backward reserve move only onsets that cannot fit. Imported and
/// manually edited timings never pass through this function.
fn fit_marks(
  marks : Array[@timeline.Mark],
  lower : Int32,
  end : Int32,
  weak : Array[Int32],
) -> Bool {
  let n = marks.length()
  if n == 0 || lower < 0 || end <= lower || n > (end - lower) / MIN_DRAG_MS {
    return false
  }
  let mut floor = lower
  for i, m in marks {
    let limit = end - (n - i) * MIN_DRAG_MS
    let at = m.start_ms.max(floor).min(limit)
    if at != m.start_ms {
      marks[i] = { ..m, start_ms: at, }
      if !weak.contains(i) {
        weak.push(i)
      }
    }
    floor = at + MIN_DRAG_MS
  }
  weak.sort()
  true
}
