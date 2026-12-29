///|
/// A reviewable change, never a new start time. Scores describe evidence
/// for a continuing pitched sound, not the probability of a correct lyric.
#derive(ToJson, FromJson)
pub struct TailSuggestion {
  row : Int32
  old_ms : Int32
  end_ms : Int32
  score : Int32
  crosses_stop : Bool
  limit_ms : Int32
  identity : Int32
}

///|
priv struct TailFrame {
  level : Double
  period : Int32
  strength : Double
}

///|
/// Inspect 50 ms at about 4 kHz. Box averaging retains low vocal
/// harmonics without allocating another copy of the recording.
fn tail_frame(w : @audio.Wave, start_ms : Int32) -> TailFrame {
  let mut cursor = (start_ms.to_int64() * w.rate.to_int64() / 1000L).to_int()
  let samples = FixedArray::make(200, 0.0)
  let mut mean = 0.0
  let mut phase = 0
  for k in 0..<200 {
    phase += w.rate
    let n = phase / 4000
    phase = phase % 4000
    let mut value = 0.0
    for _ in 0..<n {
      let pos = cursor * w.stride
      guard! w.pcm[pos:] is [i16le(a), ..]
      value += a.to_double()
      if w.stride == 4 {
        guard! w.pcm[pos + 2:] is [i16le(b), ..]
        value += b.to_double()
      }
      cursor += 1
    }
    samples[k] = value / (n * w.stride).to_double() / 16384.0
    mean += samples[k]
  }
  mean /= 200.0
  let mut energy = 0.0
  for k in 0..<200 {
    samples[k] -= mean
    energy += samples[k] * samples[k]
  }
  let level = (energy / 200.0).sqrt()
  if level < 0.003 {
    return { level, period: 0, strength: 0.0, }
  }
  // Prefer the shortest convincing local peak. Keeping several periods
  // under consideration avoids mistaking a chorus harmonic for a new attack.
  let r = FixedArray::make(56, 0.0)
  let mut peak = 0.0
  for lag in 3..<56 {
    let mut dot = 0.0
    for i in lag..<200 {
      dot += samples[i] * samples[i - lag]
    }
    r[lag] = dot / energy
    if lag > 4 && r[lag - 1] > r[lag - 2] && r[lag - 1] >= r[lag] {
      peak = peak.max(r[lag - 1])
    }
  }
  for lag in 4..<55 {
    if r[lag] >= 0.36 &&
      r[lag] >= peak * 0.78 &&
      r[lag] > r[lag - 1] &&
      r[lag] >= r[lag + 1] {
      return { level, period: lag, strength: peak, }
    }
  }
  { level, period: 0, strength: peak, }
}

///|
fn same_period(a : Int32, b : Int32) -> Bool {
  a > 0 && b > 0 && (a - b).abs() <= (a.min(b) / 5).max(1)
}

///|
/// Look for sound already in progress immediately before the end.
/// A short reverberation tail, a new attack after a rest, or a remote
/// burst of crowd noise is not sufficient evidence.
fn tail_continuation(
  w : @audio.Wave,
  old : Int32,
  limit : Int32,
) -> (Int32, Int32)? {
  let a = tail_frame(w, old - 150)
  let b = tail_frame(w, old - 100)
  let c = tail_frame(w, old - 50)
  let period = if same_period(c.period, b.period) ||
    same_period(c.period, a.period) {
    c.period
  } else if same_period(a.period, b.period) {
    b.period
  } else {
    return None
  }
  let level = (a.level + b.level + c.level) / 3.0
  guard level >= 0.009 && c.level >= level * 0.35 else { return None }
  let floor = (level * 0.23).max(0.005)
  let mut prev = c.level
  let mut missed = 0
  let mut frames = 0
  let mut held = 0
  let mut support = 0.0
  let mut initial = 0.0
  let mut end = old
  for start = old; start <= limit - 50; start = start + 25 {
    let f = tail_frame(w, start)
    if f.level > prev.max(level * 0.5) * 2.65 {
      break
    }
    prev = f.level
    frames += 1
    if frames <= 8 {
      initial += f.level
    }
    if f.level < floor || !same_period(period, f.period) {
      missed += 1
      if missed >= 3 {
        break
      }
    } else {
      missed = 0
      end = start + 50
      support += f.strength
      held += 1
    }
  }
  guard held >= 7 &&
    end - old >= 225 &&
    initial >= 8.0 * level * 0.50 &&
    held * 5 >= frames * 3 else {
    return None
  }
  // If a later lyric is already starting, never include its onset.
  let score = (100.0 *
    (support * 0.65 + held.to_double() * 0.35) /
    frames.to_double())
    .round()
    .to_int()
  Some((end, score.min(100)))
}

///|
/// A bare stop cannot be assigned independently to simultaneous lines.
/// Do not guess which part is sustaining in overlapping lyrics.
fn Project::tail_limit(self : Project, row : Int32, duration : Int32) -> Int32? {
  guard self.cues.get(row) is Some(cue) && cue.end_ms - cue.start_ms >= 150 else {
    return None
  }
  let limit = if self.cues.get(row + 1) is Some(next) {
    next.start_ms.min(duration)
  } else {
    duration
  }
  guard limit > cue.end_ms && limit - cue.end_ms >= 225 else { return None }
  Some(cue.end_ms + (limit - cue.end_ms).min(4000))
}

///|
/// Bind a proposal to its original lyric, marks, stop and adjacent
/// boundary. This token is only a stale-edit check across the worker.
fn Project::tail_identity(
  self : Project,
  row : Int32,
  end_ms : Int32,
  limit_ms : Int32,
) -> Int32 {
  let hash = Hasher(seed=73)
  let cue = self.cues[row]
  hash.combine_int(row)
  hash.combine_string(cue.text)
  hash.combine_int(cue.start_ms)
  hash.combine_int(cue.end_ms)
  hash.combine_int(self.stops.get(row).unwrap_or(-1))
  hash.combine_int(self.cues.get(row + 1).map(c => c.start_ms).unwrap_or(-1))
  for m in cue.marks {
    hash.combine_int(m.start_ms)
    hash.combine_string(m.text)
  }
  hash.combine_int(end_ms)
  hash.combine_int(limit_ms)
  hash.finalize()
}

///|
/// Inspect only the neighbourhood of each unlocked release. Use separated
/// vocals when available: a sustained instrument may also be periodic.
pub fn Project::suggest_tails(
  self : Project,
  voice : Bytes,
  locked~ : Array[Int32] = [],
) -> Array[TailSuggestion] {
  guard @audio.parse_wave(voice) is Ok(w) && w.rate >= 8000 && w.rate <= 96000 else {
    return []
  }
  let duration = ((w.pcm.length() / w.stride).to_int64() *
  1000L /
  w.rate.to_int64()).to_int()
  let suggestions = []
  let mut previous_end = 0
  for row, cue in self.cues {
    let overlap = previous_end > cue.start_ms
    previous_end = previous_end.max(cue.end_ms)
    if overlap || locked.contains(row) {
      continue
    }
    guard self.tail_limit(row, duration) is Some(limit_ms) &&
      tail_continuation(w, cue.end_ms, limit_ms) is Some((end_ms, score)) else {
      continue
    }
    // A drone through the entire search horizon has no observed release.
    if end_ms - cue.end_ms == 4000 &&
      duration > end_ms &&
      self.cues.get(row + 1).map(c => c.start_ms) != Some(end_ms) {
      continue
    }
    let stop = self.stops.get(row)
    suggestions.push(TailSuggestion::{
      row,
      old_ms: cue.end_ms,
      end_ms,
      score,
      limit_ms,
      crosses_stop: stop is Some(bound) && end_ms > bound,
      identity: self.tail_identity(row, end_ms, limit_ms),
    })
  }
  suggestions
}

///|
/// Apply only on explicit confirmation. Unmarked LRC requires a bare
/// stop to preserve the new release through an export and re-import.
pub fn Project::apply_tail(
  self : Project,
  suggestion : TailSuggestion,
  locked~ : Array[Int32] = [],
) -> Project? {
  let row = suggestion.row
  let end = suggestion.end_ms
  guard !locked.contains(row) &&
    self.cues.get(row) is Some(cue) &&
    suggestion.score >= 0 &&
    suggestion.score <= 100 &&
    cue.end_ms == suggestion.old_ms &&
    end > cue.end_ms &&
    end - cue.end_ms >= 225 &&
    self.tail_limit(row, suggestion.limit_ms) == Some(suggestion.limit_ms) &&
    end <= suggestion.limit_ms &&
    suggestion.identity == self.tail_identity(row, end, suggestion.limit_ms) else {
    return None
  }
  for i in 0..<row {
    if self.cues[i].end_ms > cue.start_ms {
      return None
    }
  }
  let crosses = self.stops.get(row) is Some(stop) && end > stop
  guard crosses == suggestion.crosses_stop else { return None }
  let cues = self.cues.copy()
  let stops = self.stops.copy()
  cues[row] = { ..cue, end_ms: end, }
  if crosses || cue.marks.is_empty() {
    stops[row] = end
  }
  Some({ cues, stops, })
}
