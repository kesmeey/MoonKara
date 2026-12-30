///|
/// Positive lag means the comparison track sounds later than the reference.
#derive(ToJson)
pub struct Probe {
  at_ms : Int32
  lag_ms : Int32?
  similarity : Double
  source : String
}

///|
#derive(ToJson)
pub struct Sync {
  kind : String
  lag_ms : Int32?
  change_ms : Int32?
  interval_ms : (Int32, Int32)?
  probes : Array[Probe]
}

///|
/// Normalize local attacks independently of mastering level. Envelope samples
/// arrive every ten milliseconds, regardless of the input sample rate.
fn attacks(w : Envelope) -> Array[Double] {
  let e = w.energy
  Array::makei(e.length(), i => {
    let p = if i == 0 { e[i] } else { e[i - 1] }
    let after = e[(i + 1).min(e.length() - 1)]
    let next = e[(i + 2).min(e.length() - 1)]
    let rise = (after + next - e[i] - p).max(0.0)
    (e[i] + after) * 0.35 + rise
  })
}

///|
fn probe(
  a : Array[Double],
  b : Array[Double],
  start : Int32,
  n : Int32,
  span : Int32,
) -> Probe {
  let center = (start + n / 2) * 10
  let mut total = 0.0
  for k in 0..<n {
    total += a[start + k]
  }
  let mean = total / n.to_double()
  let x = Array::makei(n, k => a[start + k] - mean)
  let mut power = 0.0
  for v in x {
    power += v * v
  }
  if mean < 0.0001 || power < 0.0000001 {
    return { at_ms: center, lag_ms: None, similarity: 0.0, source: "envelope", }
  }
  let lo = (-span).max(-start)
  let hi = span.min(b.length() - n - start)
  let mut best = 0.0
  let mut index = 0
  let scores = []
  for d in lo..<=hi {
    let mut sum = 0.0
    let mut sq = 0.0
    let mut dot = 0.0
    for j in 0..<n {
      let v = b[start + d + j]
      sum += v
      sq += v * v
      dot += x[j] * v
    }
    let scale = (sq - sum * sum / n.to_double()) * power
    let score = if scale <= 0.000000000001 { 0.0 } else { dot / scale.sqrt() }
    if score > best {
      best = score
      index = d
    }
    scores.push(score)
  }
  let mut rival = 0.0
  for j, s in scores {
    if (j + lo - index).abs() >= 10 {
      rival = rival.max(s)
    }
  }
  let sure = best >= 0.31 && best - rival > 0.035 && rival < best * 0.945
  {
    at_ms: center,
    lag_ms: if sure {
      Some(index * 10)
    } else {
      None
    },
    similarity: best.min(1.0),
    source: "envelope",
  }
}

///|
fn middle(xs : Array[Int32]) -> Int32 {
  let tmp = xs.copy()
  tmp.sort()
  (tmp[tmp.length() / 2] + tmp[(tmp.length() - 1) / 2]) / 2
}

///|
/// Read-only seven-window check. Reports an uncertain result for a repeated
/// rhythm, too few usable windows or offsets that fit neither simple model.
/// When the original PCM is available, verify local waveform agreement
/// independently of the level envelope. The two WAVs must correspond to
/// the supplied envelopes. Existing envelope-only clients remain supported.
pub fn diagnose(
  reference : Envelope,
  other : Envelope,
  pcm? : (Bytes, Bytes),
) -> Sync {
  let size = reference.energy.length().min(other.energy.length())
  if size < 300 {
    return classify([])
  }
  let a = attacks(reference)
  let b = attacks(other)
  let n = (size / 8).min(680).max(80)
  let span = (1000).min(size / 3)
  let margin = (size / 16).min(1100)
  let levels = Array::makei(7, i => {
    let start = margin + (size - n - 2 * margin) * i / 6
    probe(a, b, start, n, span)
  })
  guard pcm is Some((left, right)) &&
    parse_wave(left) is Ok(x) &&
    parse_wave(right) is Ok(y) &&
    x.rate <= 96000 &&
    y.rate <= 96000 else {
    return classify(levels)
  }
  let duration = x.sync_length().min(y.sync_length())
  guard duration >= (size - 1) * 10 else { return classify(levels) }
  let waves = levels.map(p => {
    waveform_probe(x, y, p.at_ms, (n * 10).min(2000), span * 10, duration)
  })
  // A missing waveform match is common for heavily processed vocals.
  // Prefer a coherent, widely distributed set of waveform matches, keeping
  // conflicting measurements visible instead of rejecting isolated shifts.
  if waves.count_if(p => p.lag_ms is Some(_)) >= 4 &&
    (waves[0].lag_ms is Some(_) || waves[1].lag_ms is Some(_)) &&
    (waves[5].lag_ms is Some(_) || waves[6].lag_ms is Some(_)) {
    return classify(waves)
  }
  classify(
    waves.mapi((i, p) => if p.lag_ms is Some(_) { p } else { levels[i] }),
  )
}

///|
fn classify(probes : Array[Probe]) -> Sync {
  let unclear : Sync = {
    kind: "uncertain",
    lag_ms: None,
    change_ms: None,
    interval_ms: None,
    probes,
  }
  let time = []
  let lag = []
  for p in probes {
    if p.lag_ms is Some(d) {
      time.push(p.at_ms)
      lag.push(d)
    }
  }
  let m = lag.length()
  if m < 3 {
    return unclear
  }
  let mid = middle(lag)
  if lag.iter().all(v => (v - mid).abs() <= 12) {
    return {
      kind: "fixed",
      interval_ms: None,
      lag_ms: Some(mid),
      change_ms: Some(0),
      probes,
    }
  }
  for k in 2..<(m - 1) {
    let before = lag[:k].to_owned()
    let after = lag[k:].to_owned()
    let x = middle(before)
    let y = middle(after)
    if (x - y).abs() >= 30 &&
      before.iter().all(v => (v - x).abs() <= 15) &&
      after.iter().all(v => (v - y).abs() <= 15) {
      return {
        kind: "splice",
        interval_ms: Some((time[k - 1], time[k])),
        change_ms: Some(y - x),
        lag_ms: None,
        probes,
      }
    }
  }
  let delta = lag[m - 1] - lag[0]
  let span_ms = time[m - 1] - time[0]
  guard span_ms > 0 && delta.abs() >= 30 else { return unclear }
  for i in 1..<(m - 1) {
    let pred = lag[0] +
      (delta.to_double() * (time[i] - time[0]).to_double() / span_ms.to_double()).to_int()
    if (lag[i] - pred).abs() > (delta.abs() / 5).max(15) {
      return unclear
    }
  }
  {
    kind: "drift",
    interval_ms: Some((time[0], time[m - 1])),
    change_ms: Some(delta),
    lag_ms: None,
    probes,
  }
}
