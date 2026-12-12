///|
test "local realignment checks inclusive row ranges, simultaneous starts and nonadjacent overlap" {
  guard @moonkara.from_lrc(
      "[00:00]あ<00:05>\n[00:01]い<00:02>\n[00:03]う\n[00:06]え\n[00:06]お",
    )
    is Ok(song) else {
    fail("import")
  }
  for pair in [(-1, 0), (3, 2), (0, 5)] {
    assert_true(
      song.realign_bounds(pair.0, pair.1, 7000) is Err("invalid_rows"),
    )
  }
  // Do not split a duet or attempt to combine its voices sequentially.
  for pair in [(3, 3), (4, 4), (3, 4), (2, 3)] {
    assert_true(
      song.realign_bounds(pair.0, pair.1, 7000) is Err("simultaneous"),
    )
  }
  guard song.realign_bounds(2, 2, 7000) is Ok(b) else { fail("bounds") }
  assert_eq(
    (b.min_ms, b.start_ms, b.end_ms, b.max_ms),
    (5000, 5000, 6000, 6000),
  )
  assert_true(song.realign_bounds(2, 2, 5024) is Err("no_room"))
  assert_true(song.realign_bounds(2, 2, -1) is Err("no_room"))
  for
    pair in [
      (4999, 5500),
      (5000, 6001),
      (5010, 5010),
      (5100, 5090),
      (5000, 5024),
    ] {
    assert_true(
      song.plan_realign(2, 2, pair.0, pair.1, 7000, {})
      is Err(Range("invalid_window")),
    )
  }
}

///|
test "replace mixed marked and unmarked rows without disturbing outside timings or lyric spaces" {
  guard @moonkara.from_lrc(
      "[00:00]星<00:00.750>\n[00:01]<00:01.120>　あい <00:02>\n[00:02]い\n[00:03]影<00:03.800>",
    )
    is Ok(song) else {
    fail("import")
  }
  let before = song.to_lrc()
  guard song.plan_realign(1, 2, 2200, 2425, 4000, {}) is Ok(plan) else {
    fail("range")
  }
  guard plan.next_window() is Some(w) else { fail("window") }
  assert_eq((w.start_ms, w.end_ms), (2200, 2425))
  // Repeated い across lines needs a separator. The old marks of the
  // first selected line should be replaced, even though it was timed.
  let labels = [29, 1, 29, 9, 29, 29, 9, 29, 29, 29, 29]
  assert_true(plan.push_window(Some(singing_peaks(labels))) is Ok(_))
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(song.to_lrc(), before)
  assert_eq(result.cues.map(c => c.text), song.cues.map(c => c.text))
  assert_eq(result.cues[1].marks.map(m => (m.start_ms, m.text)), [
    (2232, "　あ"),
    (2272, "い "),
  ])
  assert_eq(result.cues[2].marks[0].start_ms, 2332)
  assert_eq(result.cues[2].end_ms, 2425)
  assert_true(result.cues[1].end_ms <= result.cues[2].start_ms)
  let original = before.split("\n").to_array()
  let updated = result.to_lrc().split("\n").to_array()
  for i in [0, 3] {
    assert_eq(original[i].to_owned(), updated[i].to_owned())
  }
  guard @moonkara.from_lrc(result.to_lrc()) is Ok(copy) else {
    fail("roundtrip")
  }
  assert_eq(copy.to_ass(), result.to_ass())
}

///|
test "unmarked preceding row keeps its derived end when exported and imported" {
  guard @moonkara.from_lrc("[00:00]夜\n[00:01]あ\n[00:03]星") is Ok(song) else {
    fail("import")
  }
  guard song.plan_realign(1, 1, 1700, 1825, 4000, {}) is Ok(plan) else {
    fail("range")
  }
  assert_true(
    plan.push_window(Some(singing_peaks([29, 1, 29, 29, 29, 29]))) is Ok(_),
  )
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(result.cues[1].marks[0].start_ms, 1732)
  guard @moonkara.from_lrc(result.to_lrc()) is Ok(copy) else {
    fail("roundtrip")
  }
  assert_eq(copy.cues[0].end_ms, song.cues[0].end_ms)
  assert_eq(copy.cues[2].start_ms, song.cues[2].start_ms)
}

///|
test "outside readings do not matter and all errors refer to original project rows" {
  guard @moonkara.from_lrc("[00:00]龘\n[00:01]あ\n[00:02]い\n[00:03]龘")
    is Ok(song) else {
    fail("import")
  }
  let original = song.to_lrc()
  assert_true(
    song.plan_realign(2, 3, 2000, 4000, 4000, {})
    is Err(Alignment(Unreadable(4))),
  )
  assert_true(
    song.plan_realign(2, 3, 2000, 4000, 4000, { "龘": "ほし" }) is Ok(_),
  )
  guard song.plan_realign(1, 2, 1200, 1325, 4000, {}) is Ok(plan) else {
    fail("range")
  }
  assert_true(plan.finish() is Err(Alignment(InvalidFrames)))
  assert_true(plan.push_window(Some(singing_peaks([1]))) is Err(InvalidFrames))
  assert_true(
    plan.push_window(Some(singing_peaks([29, 1, 29, 29, 29, 29]))) is Ok(_),
  )
  assert_true(plan.finish() is Err(Alignment(Insufficient(3))))
  guard song.plan_realign(1, 1, 1000, 2000, 4000, {}) is Ok(quiet) else {
    fail("range")
  }
  assert_true(quiet.push_window(None) is Ok(_))
  assert_true(quiet.finish() is Err(Alignment(Insufficient(0))))
  assert_eq(song.to_lrc(), original)
}

///|
test "a short local job in a long recording maps overlapping kana windows exactly" {
  guard @moonkara.from_lrc("[10:05]あ") is Ok(song) else { fail("import") }
  assert_true(
    song.plan_realign(0, 0, 0, 600001, 700000, {}) is Err(Alignment(TooLarge)),
  )
  guard song.plan_realign(0, 0, 608000, 621005, 700000, {}, singing=false)
    is Ok(plan) else {
    fail("range")
  }
  guard plan.next_window() is Some(w) else { fail("window") }
  assert_eq((w.start_ms, w.end_ms, w.keep), (608000, 619000, 500))
  assert_true(plan.push_window(None) is Ok(_))
  guard plan.next_window() is Some(w) else { fail("window") }
  assert_eq((w.start_ms, w.end_ms, w.skip), (617000, 621005, 50))
  let right = Array::make(200, 0)
  right[195] = 4
  assert_true(plan.push_window(Some(peaks(right))) is Ok(_))
  assert_true(plan.next_window() is None)
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(
    (result.cues[0].marks[0].start_ms, result.cues[0].end_ms),
    (620912, 621005),
  )
}

///|
test "weak units use project coordinates and user readings preserve surfaces" {
  guard @moonkara.from_lrc(
      "[00:00]夜<00:00.750>\n[00:01]星\n[00:02]あい\n[00:03]朝",
    )
    is Ok(song) else {
    fail("import")
  }
  guard song.plan_realign(1, 2, 1000, 1205, 5000, { "星": "う" }) is Ok(plan) else {
    fail("range")
  }
  // Only the final い is missing a winning frame. Its line still has a
  // valid path with sufficient evidence to let the editor offer review.
  let scores = singing_peaks([29, 21, 29, 29, 29, 1, 29, 29, 29, 29])
  assert_true(plan.push_window(Some(scores)) is Ok(_))
  assert_eq(plan.weak_marks(), [])
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(result.cues[1].marks[0].text, "星")
  assert_eq(plan.weak_marks(), [(2, 1)])
}

///|
test "bounds handle a row beyond the recording and absolute millisecond limits" {
  guard @moonkara.from_lrc("[35791:23.500]あ") is Ok(song) else {
    fail("import")
  }
  guard song.realign_bounds(0, 0, 1000) is Ok(b) else { fail("outside audio") }
  assert_eq((b.start_ms, b.end_ms), (853, 1000))
  guard song.plan_realign(
      0,
      0,
      2147483582,
      2147483647,
      2147483647,
      {},
      singing=false,
    )
    is Ok(plan) else {
    fail("limit")
  }
  assert_true(plan.push_window(Some(peaks([0, 4, 0]))) is Ok(_))
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(result.cues[0].marks[0].start_ms, 2147483614)
  assert_eq(result.cues[0].end_ms, 2147483647)
}
