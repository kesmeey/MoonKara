///|
test "context returns only the missing line and trims its release at the next anchor" {
  guard @moonkara.from_lrc(
      "[00:00]あ\n[00:00.100]い\n[00:00.200]う\n[00:00.305]",
    )
    is Ok(song) else {
    fail("import")
  }
  let original = song.to_lrc()
  guard song.live_context(1, 305, {}) is Some(plan) else { fail("no context") }
  guard plan.next_window() is Some(w) else { fail("no window") }
  assert_eq((w.start_ms, w.end_ms), (0, 305))
  let input = singing_peaks([
    29, 1, 29, 29, 29, 29, 9, 29, 29, 29, 29, 21, 29, 29, 29,
  ])
  assert_true(plan.push_window(Some(input)) is Ok(_))
  guard plan.recover_live(1) is Some(candidate) else { fail("no result") }
  assert_eq((candidate.cue.start_ms, candidate.cue.end_ms), (100, 200))
  assert_eq(candidate.cue.marks[0].start_ms, 132)
  guard song.use_live(1, candidate) is Some(result) else { fail("use") }
  assert_eq(result.cues[0].marks.length() + result.cues[2].marks.length(), 0)
  assert_eq(result.cues[2].start_ms, 200)
  assert_eq(song.to_lrc(), original)
  assert_true(result.live_context(1, 305, {}) is None)
}

///|
test "live context respects stops, locks, long windows and insufficient evidence" {
  guard @moonkara.from_lrc("[00:00]あ\n[00:01]\n[00:02]い\n[00:03]う")
    is Ok(s) else {
    fail("import")
  }
  assert_true(s.live_context(0, 4000, {}) is None)
  assert_true(s.live_context(1, 20000, {}) is None)
  let notes = { ..@reading.empty_notes(), locked: [2], }
  assert_true(s.live_context(1, 4000, {}, notes~) is None)
  guard s.live_context(1, 4000, {}) is Some(plan) else {
    fail("one-sided context")
  }
  guard plan.next_window() is Some(w) else { fail("no window") }
  assert_eq((w.start_ms, w.end_ms), (2000, 4000))
  assert_true(plan.push_window(None) is Ok(_))
  assert_true(plan.recover_live(1) is None)
}
