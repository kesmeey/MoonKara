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
test "one-based diagnostics and recovery without applying offset" {
  let doc = @lrc.parse(
    "[offset:-150]\n\n[00:60]不正\n時刻なし\n[00:03.0000]精度\n[xx:foo]\n[00:04]<00:04.50>歌\n[00:05]続く",
  )
  assert_eq(doc.issues.map(i => i.line), [1, 3, 4, 5, 6, 7])
  assert_eq(doc.issues.map(i => i.message), [
    "unsupported_offset", "invalid_timestamp", "missing_timestamp", "invalid_timestamp",
    "unsupported_tag", "unsupported_tag",
  ])
  assert_eq(doc.lines.length(), 1)
  assert_eq(doc.lines[0].start_ms, 5000)
}

///|
test "overflow and malformed tags cannot wrap or lose a valid repeated time" {
  let doc = @lrc.parse(
    "[35791:23.647]端\n[35791:23.648]外\n[99999999999:30]長い\n[0:02.][0:03]歌\n[0:05",
  )
  assert_eq(doc.issues.map(i => i.line), [2, 3, 4, 5])
  assert_eq(doc.lines.map(l => l.start_ms), [3000, 2147483647])
}
