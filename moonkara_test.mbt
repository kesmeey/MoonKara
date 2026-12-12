///|
test "Japanese lyric text survives UTF-8 round trip" {
  let line = "[00:12.340]音楽の時間 🎵"
  assert_eq(@utf8.decode(@utf8.encode(line)), line)
}

///|
test "concurrent voices survive a full LRC to ASS conversion" {
  let input =
    #|[ti:夜空]
    #|[00:05.00]もう一度
    #|[00:02.00]ひかり
    #|[00:02.00]こだま
  guard @moonkara.from_lrc(input) is Ok(project) else { fail("import failed") }
  assert_eq(project.cues.length(), 3)
  let output = project.to_ass()
  let first = "Dialogue: 0,0:00:02.00,0:00:05.00,Default,,0,0,0,,"
  assert_true(output.contains("\{first}ひかり\n\{first}こだま\n"))
  assert_true(
    output.contains("0:00:05.00,0:00:09.00,Default,,0,0,0,,もう一度"),
  )
}

///|
test "reject empty and partially untimed files instead of exporting incomplete lyrics" {
  assert_true(@moonkara.from_lrc("[ti:星]") is Err(EmptyLyrics))
  let input = "[00:01]ひかり\nこだま\n[00:70]空"
  guard @moonkara.from_lrc(input) is Err(InvalidLines(issues)) else {
    fail("expected import diagnostics")
  }
  assert_eq(issues.length(), 2)
  assert_eq(issues[0].line, 2)
  assert_eq(issues[1].line, 3)
}
