///|
/// Estimate a draft, not a phonetic alignment. Return count + 1 absolute
/// millisecond boundaries, clipped to the requested interval and audio end.
/// Insufficient activity, a featureless multi-unit interval or an invalid
/// envelope leaves the line unaligned.
pub fn estimate(
  audio : Envelope,
  start_ms : Int32,
  end_ms : Int32,
  count : Int32,
) -> Array[Int32]? {
  let e = audio.energy
  let stop = end_ms.min(audio.duration_ms)
  guard audio.duration_ms > 0 &&
    e.length() == (audio.duration_ms - 1) / 10 + 1 &&
    start_ms >= 0 &&
    start_ms < stop &&
    count > 0 &&
    count <= (stop - start_ms) / 40 else {
    return None
  }
  let limit = (stop - 1) / 10 + 1
  let mut first = start_ms / 10
  let mut last = limit
  let mut peak = 0.0
  for i in first..<last {
    guard e[i] >= 0.0 && e[i] <= 1.0 else { return None }
    peak = peak.max(e[i])
  }
  guard peak >= 0.004 else { return None }
  // Require two consecutive active bins at both edges to suppress clicks.
  let gate = (peak * 0.08).max(0.002)
  while first + 1 < last && (e[first] < gate || e[first + 1] < gate) {
    first += 1
  }
  while first + 1 < last && (e[last - 1] < gate || e[last - 2] < gate) {
    last -= 1
  }
  let begin = start_ms.max(first * 10)
  let end = if last == limit { stop } else { last * 10 }
  guard count <= (end - begin) / 40 else { return None }
  if count == 1 {
    return Some([begin, end])
  }
  // Integrate activity instead of elapsed time. Rests add no mass, while
  // compression reduces the leverage of isolated loud notes.
  let mass = Array::make(last - first + 1, 0.0)
  let mut active = 0
  for i in first..<last {
    let weight = if e[i] < gate {
      0.0
    } else {
      active += 1
      (e[i] / peak).sqrt()
    }
    mass[i - first + 1] = mass[i - first] + weight
  }
  guard active >= 2 * count else { return None }
  let share = mass[last - first] / count.to_double()
  let cuts = [begin]
  let mut cursor = first + 1
  let mut previous_mass = 0.0
  let mut evidence = false
  for k in 1..<count {
    let target = k.to_double() * share
    let earliest = cuts[k - 1] + 40
    let latest = end - 40 * (count - k)
    // Adjacent search bands overlap. Two cuts inside the same long rest
    // would reserve a whole unit for silence, even when spaced 40 ms apart.
    let lower = (target - 0.75 * share).max(previous_mass + 0.25 * share)
    // Each candidate belongs to at most two search bands. Prefer a nearby
    // trough over the exact activity quantile, keeping units in order.
    while cursor < last &&
          (cursor * 10 < earliest || mass[cursor - first] < lower) {
      cursor += 1
    }
    let mut best = None
    let mut best_score = -1.0
    let mut i = cursor
    while i < last &&
          i * 10 <= latest &&
          mass[i - first] <= target + 0.75 * share {
      let distance = (mass[i - first] - target) / share
      let depth = valley(e, first, i, last, gate)
      let score = 0.45 * depth - distance * distance
      if score > best_score {
        best = Some((i, depth))
        best_score = score
      }
      i += 1
    }
    guard best is Some((index, depth)) else { return None }
    evidence = evidence || depth >= 0.12
    cuts.push(index * 10)
    previous_mass = mass[index - first]
    cursor = index + 1
  }
  guard evidence else { return None }
  cuts.push(end)
  Some(cuts)
}

///|
/// Contrast against the quieter of the two shoulders within 80 ms.
fn valley(
  energy : Array[Double],
  first : Int32,
  i : Int32,
  last : Int32,
  gate : Double,
) -> Double {
  let dip = (energy[i - 1] + energy[i]) / 2.0
  if dip < gate {
    return 1.0
  }
  let mut left = dip
  let mut right = dip
  for j in (i - 8).max(first)..<i {
    left = left.max(energy[j])
  }
  for j in i..<(i + 8).min(last) {
    right = right.max(energy[j])
  }
  1.0 - dip / left.min(right)
}
