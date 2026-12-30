///|
/// A stretch of likely singing not covered by a lyric. The score measures
/// accumulated evidence. No new lyrics or singer identities are inferred.
#derive(ToJson, FromJson, Eq)
pub(all) struct VocalGap {
  start_ms : Int32
  end_ms : Int32
  score : Int32
}

///|
const GAP_WINDOW : Int32 = 25

///|
/// Search one contiguous uncovered interval at a time. Repeated observations
/// of one CTC peak count once per 100 ms, not once per winning model frame.
fn vocal_windows(
  frames : Array[Frame],
  gate : Double,
  hits : FixedArray[Bool],
  ctc : Bool,
  start : Int32,
  stop : Int32,
  gaps : Array[VocalGap],
) -> Unit {
  let prior = gaps.length()
  for a in start..<(stop - GAP_WINDOW + 1) {
    let mut first = -1
    let mut last = -1
    let mut active = 0
    let mut strong = 0
    let mut changes = 0
    let mut onsets = 0
    let mut onset = -1
    let mut release = -1
    let mut sum = 0.0
    let mut squares = 0.0
    for i in a..<(a + GAP_WINDOW) {
      let f = frames[i]
      if hits[i] {
        if onsets == 0 {
          onset = i
        }
        onsets += 1
        release = i
      }
      if !ctc {
        let level = @math.ln(f.rms.max(0.0001))
        sum += level
        squares += level * level
      }
      // Reject diffuse audience noise, weak spill and broadband transients.
      if f.rms < gate || f.side >= 0.40 || f.tone < 0.055 {
        continue
      }
      if active == 0 {
        first = i
      }
      if last == i - 1 && active > 0 {
        let prev = frames[last]
        let mut shift = 0.0
        for j in 0..<f.bands.length() {
          shift += (prev.bands[j] - f.bands[j]).abs()
        }
        if (prev.pitch - f.pitch).abs() >= 2.0 || shift >= 0.22 {
          changes += 1
        }
      }
      active += 1
      last = i
      if f.tone >= 0.145 {
        strong += 1
      }
    }
    // A shout, sustained note or narrow burst of model activations alone
    // must not look like a missing verse. Without CTC, require stronger
    // periodic energy and level modulation (about 2.5 dB RMS).
    if active < 11 || changes < 2 || last - first < 15 {
      continue
    }
    if ctc {
      guard strong >= 4 && onsets >= 4 && release - onset >= 7 else { continue }
      first = first.max(onset - 2)
      last = last.min(release + 4)
    } else {
      let count = GAP_WINDOW.to_double()
      let mean = sum / count
      guard strong >= 10 && squares / count - mean * mean >= 0.083 else {
        continue
      }
    }
    guard last - first >= 14 else { continue }
    let score = 20 +
      active +
      strong.min(14) +
      2 * changes.min(6) +
      2 * onsets.min(14)
    let begin = first * STEP
    let end = (last + 1) * STEP
    // Bridge breaths, but never a time interval covered by a cue.
    if gaps.length() > prior &&
      gaps.last() is Some(prev) &&
      begin - prev.end_ms <= 1800 {
      gaps[gaps.length() - 1] = {
        start_ms: begin.min(prev.start_ms),
        end_ms: end.max(prev.end_ms),
        score: score.max(prev.score),
      }
    } else {
      gaps.push({ start_ms: begin, end_ms: end, score, })
    }
  }
}

///|
/// Find likely uncaptioned singing on a vocal stem, or a mix with optional
/// CTC evidence. Peaks are absolute millisecond positions, not token IDs.
/// Evidence is advisory. No text is synthesized or written to the project.
pub fn missing_vocals(
  wav : Bytes,
  cues : Array[@timeline.Cue],
  peaks~ : Array[Int32] = [],
) -> Array[VocalGap] {
  guard wav.length() <= 134217728 &&
    @audio.parse_wave(wav) is Ok(w) &&
    w.rate >= 8000 &&
    w.rate <= 96000 else {
    return []
  }
  let samples = w.pcm.length() / w.stride
  guard samples <= 1800 * w.rate else { return [] }
  let n = (samples.to_int64() * 10L / w.rate.to_int64()).to_int()
  guard n >= GAP_WINDOW else { return [] }
  // Range differences keep overlapping and unordered tracks linear in cost.
  let occupied = FixedArray::make(n + 1, 0)
  for cue in cues {
    let start = cue.start_ms.max(0).min(n * STEP)
    let end = cue.end_ms.max(0).min(n * STEP)
    if end > start {
      occupied[(start / STEP - 2).max(0)] += 1
      occupied[((end + STEP - 1) / STEP + 5).min(n)] -= 1
    }
  }
  let hits = FixedArray::make(n, false)
  for t in peaks {
    if t >= 0 && t < n * STEP {
      hits[t / STEP] = true
    }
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
  let gate = (normal * 0.11).max(0.001)
  let gaps = []
  let mut depth = 0
  let mut start = 0
  for i in 0..<=n {
    depth += occupied[i]
    if depth > 0 || i == n {
      if i - start >= GAP_WINDOW {
        vocal_windows(frames, gate, hits, !peaks.is_empty(), start, i, gaps)
      }
      start = i + 1
    }
  }
  gaps
}
