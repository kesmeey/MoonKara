///|
/// Frames assigned to one target token, excluding any surrounding blanks.
pub(all) struct Span {
  start_frame : Int32
  end_frame : Int32
}

///|
/// Two bits per cell give a maximum backtrace size of 32 MiB.
pub const MAX_CELLS : Int32 = 134217728

///|
/// Return the best CTC path as one half-open frame span per target.
/// Each score row contains logits or log probabilities for a single frame.
/// Negative infinity forbids an emission. Ties favor staying, then taking
/// one step, then skipping a blank. At the end a tied trailing blank wins.
///
/// Errors: invalid_scores, invalid_target, no_path, alignment_too_large.
pub fn align(
  scores : Array[Array[Double]],
  targets : Array[Int32],
  blank : Int32,
) -> Result[Array[Span], String] {
  let frames = scores.length()
  let n = targets.length()
  guard frames > 0 && !scores[0].is_empty() else {
    return Err("invalid_scores")
  }
  let width = scores[0].length()
  guard n > 0 && blank >= 0 && blank < width else {
    return Err("invalid_target")
  }
  // Bound work before multiplying dimensions or allocating the packed table.
  guard n <= MAX_CELLS && width <= MAX_CELLS / frames else {
    return Err("alignment_too_large")
  }
  let states = 2 * n + 1
  guard states <= MAX_CELLS / frames else { return Err("alignment_too_large") }
  let mut separators = 0
  for i, token in targets {
    guard token >= 0 && token < width && token != blank else {
      return Err("invalid_target")
    }
    if i > 0 && token == targets[i - 1] {
      separators += 1
    }
  }
  guard n + separators <= frames else { return Err("no_path") }
  // Scaling every emission by the same positive constant preserves the
  // optimum while avoiding overflow for extreme finite inputs.
  let margin = 2.0 * frames.to_double()
  let limit = @double.max_value / margin
  let mut scale = 1.0
  for row in scores {
    guard row.length() == width else { return Err("invalid_scores") }
    for x in row {
      if x.is_neg_inf() {
        continue
      }
      guard x.is_finite() else { return Err("invalid_scores") }
      if x.abs() > limit {
        scale = 1.0 / margin
      }
    }
  }

  // Even states emit blank. Odd states consume the next target token.
  // A single score row is updated right to left, so all predecessors
  // still contain the previous frame's score when they are read.
  let dp = FixedArray::make(states, @double.neg_infinity)
  let trace = FixedArray::make((frames * states + 15) / 16, 0)
  dp[0] = 0.0
  for t, row in scores {
    // No transition can advance more than two states. At frame zero
    // only a leading blank or the first token is reachable.
    let hi = (states - 1).min(2 * t + 1)
    let lo = (states - 2 - 2 * (frames - t - 1)).max(0)
    for s = hi; s >= lo; s = s - 1 {
      let k = s / 2
      let token = if s % 2 == 1 { targets[k] } else { blank }
      let mut best = dp[s]
      let mut delta = 0
      if s > 0 && dp[s - 1] > best {
        best = dp[s - 1]
        delta = 1
      }
      if k > 0 && token != blank && token != targets[k - 1] && dp[s - 2] > best {
        best = dp[s - 2]
        delta = 2
      }
      dp[s] = best + row[token] * scale
      let cell = t * states + s
      let word = cell / 16
      trace[word] = trace[word] | (delta << (cell % 16 * 2))
    }
  }
  let mut state = if dp[states - 1] >= dp[states - 2] {
    states - 1
  } else {
    states - 2
  }
  guard dp[state].is_finite() else { return Err("no_path") }
  let spans : Array[Span] = Array::make(n, { start_frame: 0, end_frame: 0, })
  let mut end_frame = frames
  for t = frames - 1; t >= 0; t = t - 1 {
    let cell = t * states + state
    let delta = (trace[cell / 16] >> (cell % 16 * 2)) & 3
    if delta != 0 {
      if state % 2 == 1 {
        spans[state / 2] = { start_frame: t, end_frame, }
      }
      end_frame = t
      state -= delta
    }
  }
  Ok(spans)
}
