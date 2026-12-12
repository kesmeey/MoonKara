///|
test "Japanese lyrics with BOM, metadata, CRLF and repeated tags" {
  let doc = @lrc.parse(
    "\u{FEFF}[Ti:月光]\r\n[ar:青空]\r\n[01:02.345][0:01.2] 月が昇る 🎵\r\n[0:00]\r\n[0:02.04]君と\r\n[0:03]歩こう",
  )
  assert_eq(doc.issues.length(), 0)
  assert_eq(doc.lines.map(l => l.start_ms), [1200, 2040, 3000, 62345])
  assert_eq(doc.lines.map(l => l.text), [
    "月が昇る 🎵", "君と", "歩こう", "月が昇る 🎵",
  ])
}

///|
test "simultaneous lines preserve input order and bracketed lyrics" {
  let doc = @lrc.parse(
    "[00:01]先に\n[00:01][合唱]またね\n[00:01]さよなら",
  )
  assert_eq(doc.issues.length(), 0)
  assert_eq(doc.lines.map(l => l.text), [
    "先に", "[合唱]またね", "さよなら",
  ])
}

///|
test "one-based diagnostics and recovery with a negative offset" {
  let doc = @lrc.parse(
    "[offset:-150]\n\n[00:60]不正\n時刻なし\n[00:03.0000]精度\n[xx:foo]\n[00:04]<00:04.50>歌\n[00:05]続く",
  )
  assert_eq(doc.issues.map(i => i.line), [3, 4, 5, 6])
  assert_eq(doc.issues.map(i => i.message), [
    "invalid_timestamp", "missing_timestamp", "invalid_timestamp", "unsupported_tag",
  ])
  assert_eq(doc.lines.map(l => l.start_ms), [4150, 5150])
  assert_eq(doc.lines[0].marks[0].start_ms, 4650)
  assert_eq(doc.lines[0].end_ms, None)
  assert_eq(doc.lines[1].marks.length(), 0)
}

///|
test "enhanced timing retains markup-like lyrics, symbols and spacing" {
  let doc = @lrc.parse(
    "[00:03]遠い<00:03.5>星\n[00:01]<00:01>君 🎵<空> <00:02>と<00:02.88>\n[00:04]光<00:05>",
  )
  assert_eq(doc.issues.length(), 0)
  assert_eq(doc.lines.map(l => l.line), [2, 1, 3])
  let first = doc.lines[0]
  assert_eq(first.text, "君 🎵<空> と")
  assert_eq(first.marks.map(m => m.start_ms), [1000, 2000])
  assert_eq(first.marks.map(m => m.text), ["君 🎵<空> ", "と"])
  assert_eq(first.end_ms, Some(2880))
  assert_eq(doc.lines[1].marks.map(m => m.start_ms), [3000, 3500])
  assert_eq(doc.lines[1].end_ms, None)
  assert_eq(doc.lines[2].marks.map(m => m.text), ["光"])
  assert_eq(doc.lines[2].end_ms, Some(5000))
}

///|
test "a trailing positive offset advances all timing fields exactly once" {
  let doc = @lrc.parse(
    "[00:01]<00:01.250>海<00:02>へ<00:03>\n[00:04][00:05]空\n[OFFset:+1000]",
  )
  assert_eq(doc.issues.length(), 0)
  assert_eq(doc.lines.map(l => l.start_ms), [0, 3000, 4000])
  assert_eq(doc.lines[0].marks.map(m => m.start_ms), [250, 1000])
  assert_eq(doc.lines[0].end_ms, Some(2000))
  assert_eq(doc.lines.map(l => l.line), [1, 2, 2])
}

///|
test "reject ambiguous, malformed, missing or non-increasing syllables" {
  let input =
    #|[00:02]<00:01>前
    #|[00:02]同<00:02>時
    #|[00:02]<00:03>後<00:02>ろ
    #|[00:02]<00:03><00:04>空
    #|[00:02]<00:03>
    #|[00:02]<00:60>秒
    #|[00:02]時<00:03
    #|[00:02]<-00:03>逆
    #|[00:02][00:04]<00:02>歌
    #|[00:02]君<夢>と<3
  let doc = @lrc.parse(input)
  assert_eq(doc.issues.map(i => i.line), [1, 2, 3, 4, 5, 6, 7, 8, 9])
  assert_eq(doc.issues.map(i => i.message), [
    "invalid_mark", "invalid_mark", "invalid_mark", "invalid_mark", "invalid_mark",
    "invalid_mark", "invalid_mark", "invalid_mark", "ambiguous_marks",
  ])
  assert_eq(doc.lines.map(l => l.text), ["君<夢>と<3"])
}

///|
test "offset limits, duplicates and shifted bounds are diagnosed" {
  let doc = @lrc.parse(
    "[00:00]始まり\n[offset:3600000]\n[offset:-2]\n[60:00]空",
  )
  assert_eq(doc.issues.map(i => i.line), [1, 3])
  assert_eq(doc.issues.map(i => i.message), [
    "offset_out_of_range", "invalid_offset",
  ])
  assert_eq(doc.lines[0].start_ms, 0)
  for value in ["+", "1.5", "-3600001", "99999999999999", "1秒"] {
    let bad = @lrc.parse("[offset:\{value}]")
    assert_eq(bad.issues.map(i => i.message), ["invalid_offset"])
  }
  let shifted = @lrc.parse(
    "[offset:-1]\n[35791:23.647]端\n[00:01]最<35791:23.647>後\n[00:01]終<35791:23.647>",
  )
  assert_eq(shifted.lines.length(), 0)
  assert_eq(shifted.issues.map(i => i.line), [2, 3, 4])
}

///|
test "overflow and malformed tags cannot wrap or lose a valid repeated time" {
  let doc = @lrc.parse(
    "[35791:23.647]端\n[35791:23.648]外\n[99999999999:30]長い\n[0:02.][0:03]歌\n[0:05",
  )
  assert_eq(doc.issues.map(i => i.line), [2, 3, 4, 5])
  assert_eq(doc.lines.map(l => l.start_ms), [3000, 2147483647])
}
