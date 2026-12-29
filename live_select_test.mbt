///|
fn live_fixture() -> @moonkara.Project raise {
  guard @moonkara.from_lrc(
      "[0000.00]あいう\n[0001.00]\n[0002.00]夜<00:02.75>",
    )
    is Ok(song) else {
    fail("fixture")
  }
  song
}

///|
fn live_peaks(a : Int32, b : Int32, c : Int32) -> FixedArray[Float] {
  let labels = Array::make(20, 29)
  labels[a] = 1
  labels[b] = 9
  labels[c] = 21
  singing_peaks(labels)
}

///|
test "live score uses target evidence and agrees with the ordinary singing solver" {
  let song = live_fixture()
  let strong = live_peaks(1, 5, 10)
  guard song.live_candidate(0, 6480, strong, {}) is Ok(good) &&
    song.align_kana_report(0, 6480, strong, {}, singing=true)
    is Ok((normal, weak)) &&
    song.use_live(0, good) is Some(updated) else {
    fail("strong")
  }
  assert_eq(good.score, 100)
  assert_eq(good.weak, weak)
  assert_eq(normal.to_lrc(), updated.to_lrc())
  assert_eq(song.timed_count(), 1)
  assert_eq(updated.timed_count(), 2)
  assert_true(updated.same_timing(song, 1))
  assert_eq(updated.stops.get(0), Some(1000))
  let soft = strong.map(v => v / 100.0F)
  guard song.live_candidate(0, 6480, soft, {}) is Ok(ambiguous) else {
    fail("soft")
  }
  assert_true(ambiguous.weak.is_empty())
  assert_true(ambiguous.score < good.score)
  let m = Array::make(20, 29)
  m[1] = 1
  m[5] = 9
  m[10] = 7
  guard song.live_candidate(0, 6480, singing_peaks(m), {}) is Ok(noisy) else {
    fail("noisy")
  }
  assert_eq(noisy.weak, [2])
  assert_true(noisy.score < ambiguous.score)
  assert_eq(@moonkara.compare_live(Some(noisy), Some(good)).choice, "voice")
  assert_eq(@moonkara.compare_live(Some(good), Some(noisy)).choice, "mix")
  guard updated.live_candidate(0, 6480, strong, {}) is Ok(fresh) else {
    fail("retime marked")
  }
  assert_true(updated.use_live(0, fresh) is Some(_))
}

///|
test "short spans and clamped boundaries lower a live score without discarding the candidate" {
  let song = live_fixture()
  guard song.live_candidate(0, 6480, live_peaks(1, 5, 10), {}) is Ok(relaxed) &&
    song.live_candidate(0, 6480, live_peaks(1, 3, 5), {}) is Ok(crowded) &&
    song.live_candidate(0, 6480, live_peaks(1, 2, 3), {}) is Ok(clamped) else {
    fail("crowding")
  }
  assert_true(relaxed.score > crowded.score && crowded.score > clamped.score)
  assert_eq(clamped.weak, [1, 2])
  assert_eq(
    @moonkara.compare_live(Some(crowded), Some(relaxed)).choice,
    "voice",
  )
  assert_eq(@moonkara.compare_live(Some(clamped), Some(relaxed)).deltas, [
    0, 40, 100,
  ])
}

///|
test "target coverage differentiates compounds with identical weak-unit flags" {
  let song = live_fixture()
  let dict = { "あいう": "あいう" }
  guard song.live_candidate(0, 6480, live_peaks(1, 5, 10), dict) is Ok(all) else {
    fail("full")
  }
  let labels = Array::make(20, 29)
  labels[1] = 1
  labels[5] = 9
  labels[10] = 7
  guard song.live_candidate(0, 6480, singing_peaks(labels), dict) is Ok(partial) else {
    fail("partial")
  }
  assert_true(partial.weak.is_empty() && all.weak.is_empty())
  assert_true(partial.score < all.score)
  assert_eq(@moonkara.compare_live(Some(partial), Some(all)).reason, "stronger")
  guard song.live_candidate(0, 6480, live_peaks(1, 5, 10), {}, pins=[
      { row: 0, at: 0, word: "あいう", kana: "あいう", },
    ])
    is Ok(pin) else {
    fail("pin")
  }
  assert_eq(pin.cue.marks.length(), 1)
  assert_eq(pin.score, all.score)
}

///|
test "dual review uses separate onset and tail differences, with conservative ties" {
  let song = live_fixture()
  guard song.live_candidate(0, 6480, live_peaks(1, 5, 10), {}) is Ok(a) else {
    fail("a")
  }
  let marks = a.cue.marks.copy()
  marks[2] = { ..marks[2], start_ms: 412, }
  let late = { ..a, cue: { ..a.cue, marks, end_ms: 520, }, }
  let tie = @moonkara.compare_live(Some({ ..a, score: 97, }), Some(late))
  assert_eq(tie.choice, "mix")
  assert_eq(tie.reason, "near_tie")
  assert_eq(tie.deltas, [0, 0, 200])
  assert_eq(tie.max_ms, 200)
  assert_eq(tie.tail_ms, 200)
  assert_true(tie.uncertain)
  assert_false(
    @moonkara.compare_live(Some(a), Some(late), threshold_ms=201).uncertain,
  )
  let tail = { ..a, cue: { ..a.cue, end_ms: 861, }, }
  let result = @moonkara.compare_live(Some(a), Some(tail))
  assert_eq(result.max_ms, 0)
  assert_eq(result.tail_ms, 541)
  assert_true(result.uncertain)
  assert_false(@moonkara.compare_live(Some(a), Some(a)).uncertain)
  assert_true(
    @moonkara.compare_live(Some({ ..a, score: 43, }), Some({ ..a, score: 52, })).uncertain,
  )
}

///|
test "missing source, malformed logits and incompatible token boundaries never fabricate timing" {
  let song = live_fixture()
  assert_true(
    song.live_candidate(0, 6480, singing_peaks(Array::make(20, 29)), {})
    is Err("weak_audio"),
  )
  assert_true(
    song.live_candidate(0, 6480, singing_peaks([1]), {})
    is Err("invalid_scores"),
  )
  assert_true(
    song.live_candidate(0, 22000, live_peaks(1, 5, 10), {})
    is Err("invalid_samples"),
  )
  let neither = @moonkara.compare_live(None, None)
  assert_eq(neither.choice, "none")
  assert_true(neither.deltas.is_empty() && neither.uncertain)
  let logits = live_peaks(1, 5, 10)
  guard song.live_candidate(0, 6480, logits, {}) is Ok(a) &&
    song.live_candidate(0, 6480, logits, { "あいう": "あいう" }) is Ok(b) else {
    fail("alignment")
  }
  let one = @moonkara.compare_live(None, Some(a))
  assert_true(
    one.choice == "voice" && one.reason == "voice_only" && one.uncertain,
  )
  assert_eq(@moonkara.compare_live(Some(a), None).reason, "mix_only")
  let mismatch = @moonkara.compare_live(Some(a), Some(b))
  assert_eq(mismatch.reason, "incompatible")
  assert_eq(mismatch.choice, "none")
  assert_true(mismatch.deltas.is_empty())
}

///|
test "reject stale anchors, broken text, crowded marks and releases past explicit stops" {
  let song = live_fixture()
  guard song.live_candidate(0, 6480, live_peaks(1, 5, 10), {}) is Ok(a) else {
    fail("candidate")
  }
  let c = a.cue
  let marks = c.marks.copy()
  marks[1] = { ..marks[1], start_ms: 52, }
  for
    bad in [
      { ..a, cue: { ..c, end_ms: 1001, }, },
      { ..a, cue: { ..c, marks, }, },
      { ..a, cue: { ..c, start_ms: 1, }, },
      { ..a, cue: { ..c, text: "えお", }, },
      { ..a, cue: { ..c, marks: [], }, },
      { ..a, cue: { ..c, marks: [{ start_ms: 32, text: "あ", }], }, },
      { ..a, weak: [6], },
      { ..a, score: -1, },
    ] {
    assert_true(song.use_live(0, bad) is None)
  }
  assert_true(song.use_live(-1, a) is None)
  assert_true(song.use_live(1, a) is None)
  guard song.use_live(0, a) is Some(copy) else { fail("valid") }
  c.marks.clear()
  assert_eq(copy.cues[0].marks.length(), 3)
}
