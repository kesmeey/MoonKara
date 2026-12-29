///|
/// A single track's proposal for one lyric line. A score ranks the two
/// candidates for that line. It is not a probability of accurate timing.
pub(all) struct Candidate {
  cue : @timeline.Cue
  weak : Array[Int32]
  score : Int32
}

///|
/// Deltas are absolute onset differences, one per displayed unit.
/// Empty deltas indicate that no pair was comparable. The separate
/// release difference keeps a sustained ending out of the onset metric.
#derive(ToJson)
pub struct Decision {
  choice : String
  reason : String
  uncertain : Bool
  max_ms : Int32
  tail_ms : Int32
  deltas : Array[Int32]
}

///|
/// Measure the best winning margin in each target span. Compare logits
/// only within one frame, since their absolute levels vary by recording.
/// Saturation limits the contribution of very confident isolated peaks.
fn RowSolution::clarity(self : RowSolution) -> Double {
  let mut sum = 0.0
  for i, id in self.ids {
    let span = self.spans[i]
    let mut best = 0.0
    for f in span.start_frame..<span.end_frame {
      let scores = self.scores[f]
      let mut rival = scores[0]
      for k in 1..<scores.length() {
        if k != id {
          rival = rival.max(scores[k])
        }
      }
      if scores[id] > rival {
        best = best.max((scores[id] - rival).min(4.0))
      }
    }
    sum += best
  }
  sum / (4.0 * self.ids.length().to_double())
}

///|
/// Score the shared NextFire alignment once per source. Target coverage
/// contributes 65 points, reliable display units 25 and margin 10.
/// Repeated very short spans and long, weakly supported holds reduce
/// confidence. A clean sustained note alone is not a reason to penalize it.
pub fn Project::live_candidate(
  self : Project,
  row : Int32,
  sample_count : Int32,
  logits : FixedArray[Float],
  words : Map[String, String],
  pins~ : Array[@reading.Pin] = [],
) -> Result[Candidate, String] {
  let solution = match
    self.solve_row(row, sample_count, logits, words, true, pins, true) {
    Ok(result) => result
    Err(reason) => return Err(reason)
  }
  let hits = target_hits(
    solution.scores,
    solution.ids,
    solution.spans,
    0,
    0,
    solution.ids.length(),
  )
  let coverage = hits.to_double() / solution.ids.length().to_double()
  let cue = solution.cue
  let n = cue.marks.length()
  let reliable = (n - solution.weak.length()).to_double() / n.to_double()
  let mut crowded = 0
  let mut dubious_hold = false
  for i, m in cue.marks {
    let ms = cue.unit_end(i) - m.start_ms
    if ms < 70 {
      crowded += 1
    }
    if ms > 2500 && solution.weak.contains(i) {
      dubious_hold = true
    }
  }
  let penalty = 15.0 * crowded.to_double() / n.to_double() +
    (if dubious_hold { 5.0 } else { 0.0 })
  let score = (65.0 * coverage +
    25.0 * reliable +
    10.0 * solution.clarity() -
    penalty)
    .round()
    .to_int()
    .max(0)
    .min(100)
  Ok({ cue, weak: solution.weak, score, })
}

///|
fn Candidate::valid(self : Candidate) -> Bool {
  let c = self.cue
  guard self.score >= 0 &&
    self.score <= 100 &&
    !c.marks.is_empty() &&
    c.start_ms >= 0 &&
    c.end_ms > c.start_ms else {
    return false
  }
  let mut previous = -1
  for i in self.weak {
    if i <= previous || i >= c.marks.length() {
      return false
    }
    previous = i
  }
  let mut cursor = 0
  for i, m in c.marks {
    guard m.start_ms >= c.start_ms &&
      c.unit_end(i) >= m.start_ms &&
      c.unit_end(i) - m.start_ms >= MIN_DRAG_MS &&
      !m.text.is_empty() &&
      c.text[cursor:].has_prefix(m.text) else {
      return false
    }
    cursor += m.text.length()
  }
  cursor == c.text.length()
}

///|
fn no_comparison(choice : String, reason : String) -> Decision {
  { choice, reason, uncertain: true, max_ms: 0, tail_ms: 0, deltas: [], }
}

///|
/// Compare the two entire phrases. Within a three-point margin keep
/// the mix, avoiding needless source switches on near-identical evidence.
/// Disagreement independently marks the proposal for listening.
pub fn compare_live(
  mix : Candidate?,
  voice : Candidate?,
  threshold_ms~ : Int32 = 200,
) -> Decision {
  let a = match mix {
    Some(c) if c.valid() => c
    _ =>
      if voice is Some(c) && c.valid() {
        return no_comparison("voice", "voice_only")
      } else {
        return no_comparison("none", "unavailable")
      }
  }
  guard voice is Some(b) && b.valid() else {
    return no_comparison("mix", "mix_only")
  }
  if a.cue.text != b.cue.text ||
    a.cue.start_ms != b.cue.start_ms ||
    a.cue.marks.length() != b.cue.marks.length() {
    return no_comparison("none", "incompatible")
  }
  let deltas = []
  let mut max_ms = 0
  for i, mark in a.cue.marks {
    let other = b.cue.marks[i]
    if mark.text != other.text {
      return no_comparison("none", "incompatible")
    }
    let delta = (mark.start_ms - other.start_ms).abs()
    deltas.push(delta)
    max_ms = max_ms.max(delta)
  }
  let tail_ms = (a.cue.end_ms - b.cue.end_ms).abs()
  let limit = threshold_ms.max(1)
  let tie = (a.score - b.score).abs() <= 3
  let pick_voice = !tie && b.score > a.score
  let selected = if pick_voice { b } else { a }
  {
    choice: if pick_voice {
      "voice"
    } else {
      "mix"
    },
    reason: if tie {
      "near_tie"
    } else {
      "stronger"
    },
    uncertain: max_ms >= limit || tail_ms >= limit || selected.score < 60,
    max_ms,
    tail_ms,
    deltas,
  }
}

///|
/// Apply only to the original display anchor and matching text. Recheck
/// the current window, including explicit stop markers. Callers must
/// check their track locks and get approval for replacing existing cuts.
pub fn Project::use_live(
  self : Project,
  row : Int32,
  choice : Candidate,
) -> Project? {
  guard self.cues.get(row) is Some(original) &&
    self.window_end(row) is Some(limit) &&
    choice.cue.text == original.text &&
    choice.cue.start_ms == original.start_ms &&
    choice.cue.end_ms <= limit &&
    choice.valid() else {
    return None
  }
  let cues = self.cues.copy()
  cues[row] = { ..choice.cue, marks: choice.cue.marks.copy(), }
  Some({ ..self, cues, })
}
