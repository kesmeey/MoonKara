///|
test "leading, interior and trailing blanks are outside sung spans" {
  let scores = [
    [6.0, 1.0, 0.0],
    [0.0, 6.0, 0.0],
    [0.0, 5.0, 1.0],
    [5.0, 0.0, 0.0],
    [1.0, 1.0, 4.0],
    [5.0, 2.0, 1.0],
  ]
  guard @ctc.align(scores, [1, 2], 0) is Ok(spans) else {
    fail("alignment failed")
  }
  assert_eq(spans.map(s => (s.start_frame, s.end_frame)), [(1, 3), (4, 5)])
}

///|
test "adjacent different labels can skip blanks, repeats cannot" {
  let scores = [[0.0, -5.0, -2.0], [-7.0, 0.0, -6.0]]
  guard @ctc.align(scores, [0, 1], 2) is Ok(path) else {
    fail("two-token path")
  }
  assert_eq(path.map(s => (s.start_frame, s.end_frame)), [(0, 1), (1, 2)])
  assert_true(@ctc.align(scores, [0, 0], 2) is Err("no_path"))
  let forced = Array::make(3, [0.0, -5.0, -8.0])
  guard @ctc.align(forced, [0, 0], 2) is Ok(repeat_path) else {
    fail("repeat path")
  }
  assert_eq(repeat_path.map(s => (s.start_frame, s.end_frame)), [(0, 1), (2, 3)])
}

///|
test "ties prefer trailing blank then staying in a state" {
  let scores = Array::make(8, [0.0, 0.0])
  guard @ctc.align(scores, [1], 0) is Ok(path) else { fail("tie path") }
  assert_eq(path.map(s => (s.start_frame, s.end_frame)), [(0, 1)])
  let forced_end = [[0.0, 0.0], [0.0, 1.0]]
  guard @ctc.align(forced_end, [1], 0) is Ok(stay) else {
    fail("tie ending in token")
  }
  assert_eq(stay.map(s => (s.start_frame, s.end_frame)), [(0, 2)])
}

///|
test "forbidden emissions and extreme finite logits" {
  let never = @double.neg_infinity
  let impossible = [[0.0, never], [0.0, never]]
  assert_true(@ctc.align(impossible, [1], 0) is Err("no_path"))
  assert_true(@ctc.align([[never, never]], [1], 0) is Err("no_path"))
  let high = @double.max_value
  let extreme = [[never, high], [never, high], [high, never]]
  guard @ctc.align(extreme, [1], 0) is Ok(path) else {
    fail("finite path overflowed")
  }
  assert_eq(path.map(s => (s.start_frame, s.end_frame)), [(0, 2)])
}

///|
test "bad matrices and invalid symbols are explicit errors" {
  let row = [0.0, 1.0]
  for
    matrix in [
      [],
      [[]],
      [row, [2.0]],
      [[@double.not_a_number, 0.0]],
      [[0.0, @double.infinity]],
    ] {
    assert_true(@ctc.align(matrix, [1], 0) is Err("invalid_scores"))
  }
  for tokens in [[], [-1], [0], [2]] {
    assert_true(@ctc.align([row], tokens, 0) is Err("invalid_target"))
  }
  assert_true(@ctc.align([row], [1], -1) is Err("invalid_target"))
  assert_true(@ctc.align([row], [1], 2) is Err("invalid_target"))
  let huge = Array::make(16000, row)
  assert_true(
    @ctc.align(huge, Array::make(5000, 1), 0) is Err("alignment_too_large"),
  )
  let wide = Array::make(16000, Array::make(10000, 0.0))
  assert_true(@ctc.align(wide, [1], 0) is Err("alignment_too_large"))
}

///|
/// Independent reference: enumerate frame labels in base three, collapse
/// adjacent duplicates, then discard blanks. Never expand a target lattice.
fn brute_force(scores : Array[Array[Double]], target : Array[Int32]) -> Double {
  let mut paths = 1
  for _ in scores {
    paths *= 3
  }
  let mut best = @double.neg_infinity
  for path in 0..<paths {
    let mut digits = path
    let mut last = 0
    let mut pos = 0
    let mut score = 0.0
    for row in scores {
      let label = digits % 3
      digits /= 3
      score += row[label]
      if label != 0 && label != last {
        if pos == target.length() || label != target[pos] {
          score = @double.neg_infinity
          break
        }
        pos += 1
      }
      last = label
    }
    if pos == target.length() && score > best {
      best = score
    }
  }
  best
}

///|
test "Viterbi attains the exhaustive optimum including repeated targets" {
  for frames in 1..<=6 {
    for seed in 0..<8 {
      let scores = Array::makei(frames, t => {
        Array::makei(3, symbol => {
          let code = (
              (t + 7) * (seed + 3) + (symbol + 2) * (t + 3) * (seed + 1)
            ) %
            17
          if code == 0 {
            @double.neg_infinity
          } else {
            (code - 8).to_double()
          }
        })
      })
      for target in [[1], [2], [1, 1], [1, 2], [2, 1, 2], [1, 2, 2], [1, 1, 1]] {
        let optimum = brute_force(scores, target)
        match @ctc.align(scores, target, 0) {
          Err(code) => {
            assert_eq(code, "no_path")
            assert_true(optimum.is_neg_inf())
          }
          Ok(spans) => {
            assert_true(optimum.is_finite())
            assert_eq(spans.length(), target.length())
            let labels = Array::make(frames, 0)
            for i, span in spans {
              assert_true(
                span.start_frame >= 0 &&
                span.end_frame <= frames &&
                span.start_frame < span.end_frame,
              )
              if i > 0 {
                let gap = span.start_frame - spans[i - 1].end_frame
                assert_true(gap >= 0 && (gap > 0 || target[i] != target[i - 1]))
              }
              for t in span.start_frame..<span.end_frame {
                labels[t] = target[i]
              }
            }
            let mut found = 0.0
            for t, label in labels {
              found += scores[t][label]
            }
            assert_eq(found, optimum)
          }
        }
      }
    }
  }
}
