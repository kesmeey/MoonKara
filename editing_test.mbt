///|
test "timing edits share edges, keep originals and roundtrip" {
  guard @moonkara.from_lrc("[0:01]ま<0:02>た<0:03>ね<0:04>") is Ok(song) else {
    fail("import")
  }
  guard song.retime(0, 1, 2100, 2900) is Some(edit) else { fail("edit") }
  assert_eq(edit.cues[0].marks.map(m => m.start_ms), [1000, 2100, 2900])
  assert_eq(song.cues[0].marks.map(m => m.start_ms), [1000, 2000, 3000])
  assert_eq(edit.cues[0].unit_end(0), 2100)
  assert_true(edit.retime(-1, 1, 1100, 1200) is None)
  assert_true(edit.retime(0, 3, 2900, 3100) is None)
  assert_true(edit.retime(0, 0, 900, 2000) is None)
  assert_true(edit.retime(0, 1, 1000, 2000) is None)
  assert_true(edit.retime(0, 1, 2200, 2200) is None)
  assert_true(edit.retime(0, 1, 2300, 4000) is None)
  guard edit.retime(0, 2, 3000, 5000) is Some(last) else { fail("last") }
  guard @moonkara.from_lrc(last.to_lrc()) is Ok(copy) else { fail("roundtrip") }
  assert_eq(copy.cues[0].end_ms, 5000)
  assert_eq(copy.to_ass(), last.to_ass())
}

///|
test "whole song shift handles simultaneous voices and numeric limits" {
  guard @moonkara.from_lrc("[0:01]光<0:02>る<0:03>\n[0:01]夜") is Ok(song) else {
    fail("import")
  }
  guard song.shift(-1000) is Some(shifted) else { fail("shift") }
  assert_eq(shifted.cues.map(c => c.start_ms), [0, 0])
  assert_eq(shifted.cues[0].marks[1].start_ms, 1000)
  assert_eq(shifted.cues[1].end_ms, 4000)
  assert_eq(song.cues[1].start_ms, 1000)
  assert_true(song.shift(-1001) is None)
  assert_true(song.shift(2147483647) is None)
  assert_true(song.retime(1, 0, 1000, 1100) is None)
}
