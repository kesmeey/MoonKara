///|
test "offset, initial silence and exact centisecond sums survive roundtrip" {
  let input = "[offset:+100]\n[0:01.100]<0:01.156>夜<0:01.224>空<0:01.295>に<0:01.363>\n[0:02.100]星"
  guard @moonkara.from_lrc(input) is Ok(song) else { fail("import") }
  assert_eq(song.timed_count(), 1)
  assert_eq(song.cues[0].text, "夜空に")
  assert_eq(song.cues[0].unit_end(0), 1124)
  assert_eq(song.cues[0].unit_end(2), 1263)
  let ass = song.to_ass()
  assert_true(
    ass.contains(
      "0:00:01.00,0:00:01.26,Karaoke,,0,0,0,,{\\k6}\u{200B}{\\kf6}夜{\\kf8}空{\\kf6}に",
    ),
  )
  assert_true(ass.contains("Default,,0,0,0,,星"))
  let normalized = song.to_lrc()
  assert_eq(
    normalized, "[00:01.000]<00:01.056>夜<00:01.124>空<00:01.195>に<00:01.263>\n[00:02.000]星\n",
  )
  guard @moonkara.from_lrc(normalized) is Ok(copy) else {
    fail("second import")
  }
  assert_eq(copy.to_ass(), ass)
  assert_eq(copy.to_lrc(), normalized)
}

///|
test "long lines, sub-frame units and override characters" {
  let input = "[00:01]響<00:06.120>く\n[00:10]花<00:10.003>{\\i1}びら<00:10.007>"
  guard @moonkara.from_lrc(input) is Ok(song) else { fail("import") }
  assert_eq(song.cues[0].end_ms, 7120)
  assert_true(song.to_ass().contains("{\\kf0}花{\\kf1}｛＼i1｝びら"))
  assert_true(
    @moonkara.from_lrc("[00:01]音<35791:23.647>色") is Err(InvalidStart(_)),
  )
}

///|
test "explicit ends can overlap a duet and are never capped" {
  guard @moonkara.from_lrc("[00:00]歌<00:04>おう<00:09>\n[00:02]声")
    is Ok(song) else {
    fail("import")
  }
  assert_eq(song.cues[0].end_ms, 9000)
  assert_eq(song.cues[1].end_ms, 6000)
  assert_true(song.to_ass().contains("{\\kf400}歌{\\kf500}おう"))
}
