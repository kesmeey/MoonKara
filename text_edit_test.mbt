///|
test "parallel lyrics preserve the first audible onset, exact releases and concurrent starts" {
  guard @moonkara.from_lrc(
      "[00:01]<00:01.350>夜<00:01.600>空<00:02.960>\n[00:01]星\n[00:04]朝<00:11>",
    )
    is Ok(original) else {
    fail("import")
  }
  let before = original.to_lrc()
  guard original.parallel_text(
      "\u{FEFF}　よぞら　\r\n\n ほし\t\r\nあさ\n",
    )
    is Ok(track) else {
    fail("new lyrics")
  }
  assert_eq(track.cues.map(c => c.text), ["よぞら", "ほし", "あさ"])
  assert_eq(track.timed_count(), 3)
  assert_eq(track.cues.map(c => c.marks[0].start_ms), [1350, 1000, 4000])
  for i, cue in track.cues {
    let prior = original.cues[i]
    assert_eq((cue.start_ms, cue.end_ms), (prior.start_ms, prior.end_ms))
    assert_eq(cue.marks.length(), 1)
    assert_eq(cue.marks[0].text, cue.text)
  }
  assert_eq(original.to_lrc(), before)
}

///|
test "parallel lyrics must match all rows with no implicit copying" {
  guard @moonkara.from_lrc("[00:00]春\n[00:03]空") is Ok(track) else {
    fail("import")
  }
  for
    input in [
      "", "空\n", "\n春\n　", "花\n雪\n朝", "[00:01]星\n空", "春\n<00:04>空",
    ] {
    assert_true(track.parallel_text(input) is Err("invalid"))
  }
  assert_true(track.parallel_text("あ".repeat(1048577)) is Err("size"))
}

///|
test "literal replacement counts nonoverlapping matches, respects row scope and leaves timestamps intact" {
  guard @moonkara.from_lrc(
      "[00:01]<00:01.130>こここここ<00:01.800>でも<00:02.300>\n[00:03]ここ.ここ",
    )
    is Ok(track) else {
    fail("import")
  }
  let before = track.to_lrc()
  guard track.replace_text("ここ", "どこか") is Ok((all, n)) else {
    fail("all")
  }
  assert_eq(n, 4)
  assert_eq(all.cues.map(c => c.text), [
    "どこかどこかこでも", "どこか.どこか",
  ])
  assert_eq(all.cues[0].marks.map(m => (m.start_ms, m.text)), [
    (1130, "どこかどこかこ"),
    (1800, "でも"),
  ])
  assert_eq(all.cues[0].end_ms, 2300)
  assert_true(all.cues[1].marks.is_empty())
  guard track.replace_text("ここ", "そこ", row=1) is Ok((one, 2)) else {
    fail("single")
  }
  assert_eq(one.cues[0].text, track.cues[0].text)
  assert_eq(one.cues[1].text, "そこ.そこ")
  guard track.replace_text(".", "$&") is Ok((literal, 1)) else {
    fail("literal")
  }
  assert_eq(literal.cues[1].text, "ここ$&ここ")
  assert_true(track.replace_text("ここ", "ここここ", row=0) is Ok((_, 2)))
  assert_true(track.replace_text("流れ星", "夜") is Ok((_, 0)))
  assert_eq(track.to_lrc(), before)
}

///|
test "cross-unit replacement apportions each compound by Unicode scalars even with earlier length changes" {
  guard @moonkara.from_lrc(
      "[00:00]夜空夜<00:01>空夜<00:02>空夜空<00:03>\n[00:04]夜<00:05>空<00:06>",
    )
    is Ok(track) else {
    fail("import")
  }
  guard track.replace_text("夜空", "𠮷🎵") is Ok((wide, 5)) else {
    fail("astral")
  }
  assert_eq(wide.cues[0].marks.map(m => m.text), [
    "𠮷🎵𠮷", "🎵𠮷", "🎵𠮷🎵",
  ])
  assert_eq(wide.cues[1].marks.map(m => m.text), ["𠮷", "🎵"])
  guard wide.replace_text("𠮷🎵", "夜空") is Ok((back, 5)) else {
    fail("narrow")
  }
  assert_eq(back.to_lrc(), track.to_lrc())
  guard track.replace_text("空夜空夜空", "星を探して")
    is Ok((changed, 1)) else {
    fail("three units")
  }
  assert_eq(changed.cues[0].marks.map(m => m.text), [
    "夜星を", "探し", "て夜空",
  ])
  assert_true(wide.replace_text("𠮷🎵", "夏空") is Ok(_))
  assert_true(track.replace_text("夜空", "🎵") is Err("boundary"))
  assert_true(track.replace_text("夜空", "星の海") is Err("boundary"))
}

///|
test "deletion never empties a lyric unit and failure on a later line is atomic" {
  guard @moonkara.from_lrc("[00:00]夜空\n[00:01]夜<00:02>星空<00:03>")
    is Ok(track) else {
    fail("import")
  }
  let before = track.to_lrc()
  guard track.replace_text("空", "") is Ok((copy, 2)) else {
    fail("safe delete")
  }
  assert_eq(copy.cues.map(c => c.text), ["夜", "夜星"])
  assert_eq(copy.cues[1].marks[1].text, "星")
  assert_true(track.replace_text("夜", "") is Err("boundary"))
  assert_true(track.replace_text("夜", "　", row=1) is Err("boundary"))
  assert_true(track.replace_text("夜空", "") is Err("boundary"))
  assert_true(track.replace_text("夜星", "") is Err("boundary"))
  assert_eq(track.to_lrc(), before)
}

///|
test "timestamp injection and malformed replacement text are rejected before commit" {
  guard @moonkara.from_lrc("[00:01]星\n[00:03]夜空<00:05>") is Ok(track) else {
    fail("import")
  }
  for needle in ["", "\n", "\r", "\u0000"] {
    assert_true(track.replace_text(needle, "朝") is Err("empty"))
  }
  for
    bad in [
      "[00:04]朝", " 朝", "朝 ", "朝\n星", "朝\r星", "朝\u0000星", "<00:06>朝",
    ] {
    assert_true(track.replace_text("星", bad) is Err("invalid"))
  }
  // Even a syntactically valid extra mark would silently change the next import.
  assert_true(track.replace_text("夜", "朝<00:04>") is Err("invalid"))
  assert_true(track.replace_text("空", "<00:70>星") is Err("invalid"))
  for row in [-2, 2] {
    assert_true(track.replace_text("星", "朝", row~) is Err("invalid"))
  }
}

///|
test "growth is limited across the track before excessive expansion" {
  let row = "あ".repeat(2100)
  guard @moonkara.from_lrc("[00:00]" + row + "\n[00:04]" + row) is Ok(track) else {
    fail("import")
  }
  assert_true(track.replace_text("あ", "星".repeat(256)) is Err("size"))
  assert_true(track.replace_text("あ", "星".repeat(1048577)) is Err("size"))
}
