///|
test "drag a shared edge and clamp at its two neighbors" {
  guard @moonkara.from_lrc("[00:01]<00:01.2>あ<00:01.5>し<00:01.8>た<00:02>")
    is Ok(song) else {
    fail("parse")
  }
  assert_eq(song.edge_range(0, 0), Some((1000, 1460)))
  assert_eq(song.edge_range(0, 1), Some((1240, 1760)))
  assert_eq(song.edge_range(0, 3), Some((1840, 2147483647)))
  assert_true(song.drag_edge(0, 4, 2000) is None)
  assert_true(song.drag_edge(0, -1, 2000) is None)
  assert_true(song.drag_edge(1, 0, 1200) is None)
  guard song.drag_edge(0, 1, 20) is Some(early) else { fail("start") }
  guard song.drag_edge(0, 1, 2300) is Some(late) else { fail("end") }
  assert_eq(early.cues[0].unit_end(0), 1240)
  assert_eq(late.cues[0].marks[1].start_ms, 1760)
  assert_eq(song.cues[0].unit_end(0), 1500)
  guard early.drag_edge(0, 3, 1801) is Some(trim) else { fail("trim") }
  assert_eq(trim.cues[0].end_ms, 1840)
  assert_eq(early.cues[0].end_ms, 2000)
}

///|
test "existing tiny durations and maximum times do not overflow on drag" {
  guard @moonkara.from_lrc("[35791:23.645]ね<35791:23.646>え<35791:23.647>")
    is Ok(song) else {
    fail("parse")
  }
  assert_eq(song.edge_range(0, 0), Some((2147483645, 2147483645)))
  assert_eq(song.edge_range(0, 1), Some((2147483646, 2147483646)))
  assert_eq(song.edge_range(0, 2), Some((2147483647, 2147483647)))
}

///|
test "manual onset capture is all or nothing and preserves Japanese text" {
  guard @moonkara.from_lrc("[0:01]きょう！\n[0:02]あした") is Ok(song) else {
    fail("parse")
  }
  assert_true(song.drag_edge(0, 0, 1200) is None)
  assert_true(song.mark_by_taps(0, []) is None)
  assert_true(song.mark_by_taps(0, [1000]) is None)
  assert_true(song.mark_by_taps(0, [1000, 1001]) is None)
  assert_true(song.mark_by_taps(0, [1500, 1200]) is None)
  assert_true(song.mark_by_taps(0, [999, 1300]) is None)
  assert_true(song.mark_by_taps(0, [1100, 1961]) is None)
  guard song.mark_by_taps(0, [1100, 1300]) is Some(done) else { fail("finish") }
  assert_eq(song.timed_count(), 0)
  assert_eq(done.timed_count(), 1)
  assert_true(done.mark_by_taps(0, [1200, 1300]) is None)
  assert_eq(done.cues[0].marks.map(m => m.text), ["きょ", "う！"])
  guard @moonkara.from_lrc(done.to_lrc()) is Ok(again) else { fail("reimport") }
  assert_eq(again.to_ass(), done.to_ass())
}
