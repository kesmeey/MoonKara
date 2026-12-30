///|
fn Wave::sync_length(self : Wave) -> Int32 {
  ((self.pcm.length() / self.stride).to_int64() * 1000L / self.rate.to_int64()).to_int()
}

///|
/// Average all frames in each millisecond. Using absolute frame indices
/// avoids phase drift for e.g. 44.1 kHz and allows different input rates.
/// Light pre-emphasis reduces long, ambiguous bass-note correlations.
fn Wave::sync_window(
  self : Wave,
  start : Int32,
  n : Int32,
) -> FixedArray[Double] {
  let mut previous = 0.0
  let mut pos = (start.to_int64() * self.rate.to_int64() / 1000L).to_int()
  FixedArray::makei(n, i => {
    let end = ((start + i + 1).to_int64() * self.rate.to_int64() / 1000L).to_int()
    let mut total = 0.0
    let count = end - pos
    while pos < end {
      total += self.mono(pos)
      pos += 1
    }
    let v = total / count.to_double() / 32768.0
    let high = v - 0.65 * previous
    previous = v
    high
  })
}

///|
/// Search a sparse subset of the waveform for the winning lag. Check
/// a disjoint subset at the winning lag before accepting the result.
fn waveform_probe(
  a : Wave,
  b : Wave,
  center : Int32,
  n : Int32,
  span : Int32,
  duration : Int32,
) -> Probe {
  let start = center - n / 2
  let lo = (-span).max(-start)
  let hi = span.min(duration - start - n)
  let x = a.sync_window(start, n)
  let y = b.sync_window(start + lo, n + hi - lo)
  let mut peak = 0.0
  let mut index = 0
  let scores = FixedArray::make(hi - lo + 1, 0.0)
  let mut confirmed = 0.0
  for phase in [1, 2] {
    let mut sum = 0.0
    let mut sq = 0.0
    let count = (n - phase + 2) / 3
    for j in 0..<count {
      let v = x[phase + 3 * j]
      sum += v
      sq += v * v
    }
    let mean = sum / count.to_double()
    let power = sq - sum * mean
    let floor = 0.00000004 * count.to_double()
    if power <= floor {
      break
    }
    let left = FixedArray::makei(count, j => x[phase + 3 * j] - mean)
    let first = if phase == 1 { 0 } else { index }
    let last = if phase == 1 { hi - lo } else { index }
    for offset in first..<=last {
      let mut dot = 0.0
      let mut total = 0.0
      let mut energy = 0.0
      for j in 0..<count {
        let v = y[offset + phase + 3 * j]
        dot += left[j] * v
        total += v
        energy += v * v
      }
      let variance = energy - total * total / count.to_double()
      if variance <= floor {
        continue
      }
      let score = (dot / (power * variance).sqrt()).min(1.0)
      if phase == 1 {
        scores[offset] = score
        if score > peak {
          peak = score
          index = offset
        }
      } else {
        confirmed = score
      }
    }
    if peak < 0.32 {
      break
    }
  }
  let mut rival = 0.0
  for i, value in scores {
    if (i - index).abs() >= 12 {
      rival = rival.max(value)
    }
  }
  let sure = confirmed >= 0.28 && peak - rival >= 0.055 && rival < peak * 0.91
  let lag = index + lo
  // Report in the same 10 ms units as the original drift/splice model.
  let rounded = if lag < 0 { (lag - 5) / 10 * 10 } else { (lag + 5) / 10 * 10 }
  {
    at_ms: center,
    lag_ms: if sure {
      Some(rounded)
    } else {
      None
    },
    similarity: peak,
    source: "waveform",
  }
}
