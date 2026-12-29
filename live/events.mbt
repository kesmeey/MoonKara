///|
/// Review candidates, never edits or identities. A negative row denotes
/// a non-lyric interval. Scores measure supporting features, not probability.
#derive(ToJson, FromJson, Eq)
pub struct Event {
  kind : String
  start_ms : Int32
  end_ms : Int32
  score : Int32
  row : Int32
}

///|
/// One 64 ms Hann window every 100 ms. Analyze only the isolated vocal stem.
priv struct Frame {
  rms : Double
  side : Double
  tone : Double
  multi : Bool
  pitch : Double
  bands : FixedArray[Double]
}

///|
const STEP : Int32 = 100

///|
const N : Int32 = 512

///|
priv struct Spectrum {
  re : FixedArray[Double]
  im : FixedArray[Double]
  cos : FixedArray[Double]
  sin : FixedArray[Double]
  rev : FixedArray[Int32]
}

///|
fn spectrum() -> Spectrum {
  let delta = 2.0 * @math.PI / N.to_double()
  let rev = FixedArray::make(N, 0)
  for i in 1..<N {
    rev[i] = (rev[i / 2] >> 1) + i % 2 * (N / 2)
  }
  {
    re: FixedArray::make(N, 0.0),
    im: FixedArray::make(N, 0.0),
    cos: FixedArray::makei(N, i => @math.cos(delta * i.to_double())),
    sin: FixedArray::makei(N / 2, i => @math.sin(delta * i.to_double())),
    rev,
  }
}

///|
/// Downmix with antiphase protection and a box prefilter when decimating
/// to 8 kHz. Side energy and level come from the original stereo samples.
fn Spectrum::frame(
  self : Spectrum,
  w : @audio.Wave,
  start : Int32,
  gate : Double,
) -> Frame {
  let mut mid = 0.0
  let mut side = 0.0
  let mut pos = start
  let re = self.re
  let im = self.im
  for i in 0..<N {
    let stop = start + (i + 1) * w.rate / 8000
    let mut mono = 0.0
    let mut diff = 0.0
    let count = (stop - pos).to_double()
    while pos < stop {
      let offset = pos * w.stride
      guard! w.pcm[offset:] is [i16le(l), ..]
      let r = if w.stride == 4 {
        guard! w.pcm[offset + 2:] is [i16le(v), ..]
        v
      } else {
        l
      }
      mono += (l + r).to_double()
      diff += (l - r).to_double()
      pos += 1
    }
    mono = mono / count / 65536.0
    diff = diff / count / 65536.0
    mid += mono * mono
    side += diff * diff
    let weight = (1.0 - self.cos[i]) * 0.5
    re[self.rev[i]] = mono * weight
    im[self.rev[i]] = diff * weight
  }
  let rms = ((mid + side) / N.to_double()).sqrt()
  let width = side / (side + mid + 1.0e-15)
  let bands = FixedArray::make(6, 0.0)
  if rms < gate {
    return { rms, side: width, tone: 0.0, multi: false, pitch: 0.0, bands, }
  }
  for i in 0..<N {
    if side > mid {
      re[i] = im[i]
    }
    im[i] = 0.0
  }
  let mut half = 1
  while half < N {
    let step = N / (2 * half)
    for k in 0..<half {
      let wr = self.cos[k * step]
      let wi = -self.sin[k * step]
      for i = k; i < N; i = i + 2 * half {
        let j = i + half
        let a = re[j] * wr - im[j] * wi
        let b = re[j] * wi + im[j] * wr
        re[j] = re[i] - a
        im[j] = im[i] - b
        re[i] += a
        im[i] += b
      }
    }
    half *= 2
  }
  // Ignore sub-bass. Log-spaced bands describe spectral colour independent
  // of level. Peaks in the low bands are used only as a register proxy.
  let mut sum = 0.0
  let mut best = 0.0
  let mut peak = 0
  for i in 4..<(N / 2) {
    let value = re[i] * re[i] + im[i] * im[i]
    re[i] = value
    sum += value
    let band = if i < 12 {
      0
    } else if i < 21 {
      1
    } else if i < 36 {
      2
    } else if i < 64 {
      3
    } else if i < 120 {
      4
    } else {
      5
    }
    bands[band] += value
    if i >= 6 && i <= 52 && value > best {
      best = value
      peak = i
    }
  }
  let mut multi = false
  if best > sum * 0.045 {
    for i in 6..<52 {
      if (i - peak).abs() < 3 ||
        re[i] < best * 0.22 ||
        re[i] < re[i + 1] ||
        re[i] < re[i - 1] {
        continue
      }
      let low = i.min(peak)
      let high = i.max(peak)
      let harmonic = (high + low / 2) / low
      if (high - harmonic * low).abs() >= 2 {
        multi = true
        break
      }
    }
  }
  let mut norm = 0.0
  for i in 0..<bands.length() {
    bands[i] = bands[i].sqrt()
    norm += bands[i]
  }
  for i in 0..<bands.length() {
    bands[i] /= norm + 1.0e-15
  }
  {
    rms,
    side: width,
    tone: best / (sum + 1.0e-15),
    multi,
    pitch: peak.to_double(),
    bands,
  }
}

///|
fn rating(strength : Double) -> Int32 {
  (strength * 100.0).round().to_int().max(0).min(100)
}

///|
/// Only search non-lyric gaps for audience events. Require several
/// consecutive frames so stage clicks and isolated transients are ignored.
fn gap_events(
  frames : Array[Frame],
  gate : Double,
  events : Array[Event],
  a : Int32,
  b : Int32,
) -> Unit {
  let guard_start = events.length()
  let mut first = -1
  let mut last = -1
  let mut level = 0.0
  let mut width = 0.0
  let mut tonal = 0
  let mut active = 0
  for i in a..<=b {
    if i < b && frames[i].rms >= gate {
      if first < 0 {
        first = i
      }
      last = i
      active += 1
      level = level.max(frames[i].rms)
      width += frames[i].side
      if frames[i].tone >= 0.06 {
        tonal += 1
      }
      continue
    }
    if first < 0 || (i < b && i - last <= 2) {
      continue
    }
    if active >= 3 {
      let diffuse = width / active.to_double()
      let pitched = tonal.to_double() / active.to_double()
      let kind = if diffuse > 0.29 && active >= 5 {
        "cheer"
      } else if level > gate * 3.5 && active <= 38 && pitched > 0.2 {
        "shout"
      } else {
        "voice"
      }
      let s = 0.34 +
        0.18 * (level / (gate * 4.0)).min(1.0) +
        0.18 * (active.to_double() / 12.0).min(1.0) +
        (if kind == "cheer" { diffuse * 0.3 } else { pitched * 0.24 })
      if events.length() > guard_start &&
        events.last() is Some(prev) &&
        prev.kind == kind &&
        first * STEP - prev.end_ms <= 400 {
        events[events.length() - 1] = {
          ..prev,
          end_ms: (last + 1) * STEP,
          score: prev.score.max(rating(s)),
        }
      } else {
        events.push({
          kind,
          start_ms: first * STEP,
          end_ms: (last + 1) * STEP,
          score: rating(s),
          row: -1,
        })
      }
    }
    first = -1
    active = 0
    tonal = 0
    width = 0.0
    level = 0.0
  }
}

///|
priv struct Profile {
  bands : FixedArray[Double]
  pitch : Double
  count : Int32
  overlap : Double
  width : Double
}

///|
fn describe(
  frames : Array[Frame],
  a : Int32,
  b : Int32,
  gate : Double,
) -> Profile? {
  let bands = FixedArray::make(6, 0.0)
  let pitches = []
  let mut multi = 0
  let mut count = 0
  let mut width = 0.0
  for i in a..<b {
    let f = frames[i]
    if f.rms < gate {
      continue
    }
    count += 1
    width += f.side
    if f.multi {
      multi += 1
    }
    if f.tone > 0.05 {
      pitches.push(f.pitch)
    }
    for j in 0..<bands.length() {
      bands[j] += f.bands[j]
    }
  }
  if count < 5 || pitches.length() < 3 {
    return None
  }
  pitches.sort()
  let n = count.to_double()
  for j in 0..<bands.length() {
    bands[j] /= n
  }
  Some({
    bands,
    pitch: pitches[pitches.length() / 2],
    count,
    overlap: multi.to_double() / n,
    width: width / n,
  })
}

///|
/// Candidate transitions require changes in more than raw pitch or level.
/// Never infer a singer's identity from an acoustic difference.
fn difference(x : Profile, y : Profile) -> Double {
  let mut delta = 0.0
  for i in 0..<x.bands.length() {
    delta += (x.bands[i] - y.bands[i]).abs()
  }
  let register = @math.log2(x.pitch / y.pitch).abs().min(1.0)
  let spread = (x.width - y.width).abs()
  delta * 0.75 + register * 0.35 + spread * 0.6
}

///|
/// Scores indicate heuristic evidence only. Broad stereo crowd noise,
/// instrumental leakage and harmonized singing can be confounded.
pub fn detect(voice : Bytes, cues : Array[@timeline.Cue]) -> Array[Event] {
  guard voice.length() <= 134217728 &&
    @audio.parse_wave(voice) is Ok(w) &&
    w.rate >= 8000 &&
    w.rate <= 96000 else {
    return []
  }
  let samples = w.pcm.length() / w.stride
  if samples > 1800 * w.rate {
    return []
  }
  let duration = (samples.to_int64() * 1000L / w.rate.to_int64()).to_int()
  let n = duration / STEP
  if n < 3 {
    return []
  }
  let plan = spectrum()
  let frames = Array::makei(n, i => {
    plan.frame(
      w,
      ((i * STEP + 18).to_int64() * w.rate.to_int64() / 1000L).to_int(),
      0.0008,
    )
  })
  let levels = frames.map(f => f.rms)
  levels.sort()
  let normal = levels[n * 9 / 10].max(levels[n - 1] * 0.08)
  if normal < 0.001 {
    return []
  }
  let gate = (normal * 0.13).max(0.001)
  let mut prev = 0
  let mut previous : Profile? = None
  let mut budget = n * 8
  let events : Array[Event] = []
  for row, cue in cues {
    let start = cue.start_ms.max(0).min(duration)
    let end = cue.end_ms.max(0).min(duration)
    if start >= end {
      continue
    }
    let a = (start + STEP - 1) / STEP
    let b = end / STEP
    let gap_start = if prev > 0 { prev + 4 } else { 0 }
    if a - 2 > gap_start {
      gap_events(frames, gate, events, gap_start, a - 2)
    }
    if b <= a {
      prev = prev.max((end + STEP - 1) / STEP)
      previous = None
      continue
    }
    // Parallel cues may overlap; bound total profile work on untrusted inputs.
    budget -= b - a
    if budget < 0 {
      return events
    }
    let profile = describe(frames, a, b, gate)
    if profile is Some(p) {
      let support = p.overlap + 0.65 * p.width
      if p.count >= 8 && p.overlap >= 0.25 && support >= 0.57 {
        events.push({
          kind: "chorus",
          start_ms: start,
          end_ms: end,
          score: rating(0.3 + support * 0.65),
          row,
        })
      }
      if previous is Some(q) &&
        a >= prev &&
        a - prev < 40 &&
        p.count >= 8 &&
        q.count >= 8 {
        let distance = difference(p, q)
        if distance > 0.50 {
          events.push({
            kind: "change",
            start_ms: start,
            end_ms: end.min(start + 1500),
            score: rating(distance),
            row,
          })
        }
      }
    }
    previous = profile
    prev = prev.max((end + STEP - 1) / STEP)
  }
  let after = if prev > 0 { prev + 4 } else { 0 }
  if after < n {
    gap_events(frames, gate, events, after, n)
  }
  events.sort_by((a, b) => a.start_ms.compare(b.start_ms))
  events
}
