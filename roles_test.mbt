///|
test "response splitter preserves simultaneous lines, locks, pins and per-track review flags" {
  guard @moonkara.from_lrc(
      "[00:01]光<00:02>る<00:04>\n[00:01]空<00:01.600>へ<00:03>\n[00:05]月\n[00:06]夜\n[00:08]",
    )
    is Ok(song) else {
    fail("import")
  }
  let before = song.to_lrc()
  let notes : @reading.Notes = {
    pins: [
      { row: 1, at: 0, word: "空", kana: "そら", },
      { row: 2, at: 0, word: "月", kana: "つき", },
    ],
    locked: [1, 2],
  }
  guard song.split_responses([1, 3], notes~, weak=[(0, 1), (1, 0)], estimated=[
      1,
    ])
    is Ok((a, b)) else {
    fail("split")
  }
  assert_eq(a.song.cues.map(c => c.text), ["光る", "月"])
  assert_eq(b.song.cues.map(c => c.text), ["空へ", "夜"])
  assert_eq(a.song.cues[1].end_ms, 6000)
  assert_eq(a.song.cues[0].end_ms, 4000)
  assert_eq(b.song.cues[0].marks[1].start_ms, 1600)
  assert_eq(a.notes.locked, [1])
  assert_eq(b.notes.locked, [0])
  assert_eq(a.notes.pins[0].row, 1)
  assert_eq(b.notes.pins[0].row, 0)
  assert_eq(a.weak, [(0, 1)])
  assert_eq(b.weak, [(0, 0)])
  assert_eq(a.estimated, [])
  assert_eq(b.estimated, [0])
  assert_eq(b.song.stops[1], 8000)
  for track in [a, b] {
    guard @moonkara.from_lrc(track.song.to_lrc()) is Ok(copy) else {
      fail("reimport")
    }
    assert_eq(copy.to_ass(), track.song.to_ass())
  }
  assert_eq(song.to_lrc(), before)
}

///|
test "inline response follows an existing mark and rebases UTF-16 notes" {
  guard @moonkara.from_lrc(
      "[00:01]星🌙<00:02>（空<00:02.400>へ）<00:03>\n[00:04]",
    )
    is Ok(song) else {
    fail("import")
  }
  let notes : @reading.Notes = {
    locked: [],
    pins: [
      { row: 0, at: 0, word: "星", kana: "ほし", },
      { row: 0, at: 4, word: "空", kana: "そら", },
    ],
  }
  guard song.split_responses([], inline=true, notes~, weak=[(0, 0), (0, 2)], estimated=[
      0,
    ])
    is Ok((a, b)) else {
    fail("split")
  }
  assert_eq(a.song.cues[0].text, "星🌙")
  assert_eq(b.song.cues[0].text, "（空へ）")
  assert_eq(a.song.cues[0].end_ms, 2000)
  assert_eq(b.song.cues[0].start_ms, 2000)
  assert_eq(b.song.cues[0].marks[1].start_ms, 2400)
  assert_eq(b.song.stops[0], 4000)
  assert_eq(a.weak, [(0, 0)])
  assert_eq(b.weak, [(0, 1)])
  assert_eq(a.estimated, [0])
  assert_eq(b.estimated, [0])
  assert_eq(a.notes.pins[0].word, "星")
  assert_eq(b.notes.pins[0].at, 1)
}

///|
test "inline responses distinguish automatic suffixes from selected gaps" {
  guard @moonkara.from_lrc("[00:00]あ　い\n[00:02]花 (風)\n[00:05]")
    is Ok(song) else {
    fail("import")
  }
  guard song.split_responses([], inline=true) is Ok((a, b)) else {
    fail("auto")
  }
  assert_eq(a.song.cues.map(c => c.text), ["あ　い", "花"])
  assert_eq(b.song.cues[0].text, "(風)")
  guard song.split_responses([0], inline=true) is Ok((left, right)) else {
    fail("selected")
  }
  assert_eq(left.song.cues[0].end_ms, 1000)
  assert_eq(right.song.cues[0].start_ms, 1000)
  assert_eq(right.song.cues[0].end_ms, 2000)
  assert_eq(right.song.timed_count(), 0)
  assert_eq(@moonkara.response_boundary("雨（雲）", space=false), Some(1))
  assert_eq(@moonkara.response_boundary("星  空", space=false), None)
  assert_eq(@moonkara.response_boundary("星  空"), Some(3))
  assert_eq(@moonkara.response_boundary("星（ ）"), None)
}

///|
test "response split rejects protected and ambiguous cuts atomically" {
  guard @moonkara.from_lrc(
      "[00:00]月 (星)<00:02>\n[00:03]雪（白）\n[00:04]虹",
    )
    is Ok(song) else {
    fail("import")
  }
  let before = song.to_lrc()
  let lock : @reading.Notes = { pins: [], locked: [1], }
  let pin : @reading.Notes = {
    pins: [{ row: 1, at: 0, word: "雪（白）", kana: "ゆき", }],
    locked: [],
  }
  assert_true(song.split_responses([0], inline=true) is Err("boundary"))
  assert_true(
    song.split_responses([1], inline=true, notes=lock) is Err("locked"),
  )
  assert_true(
    song.split_responses([1], inline=true, notes=pin) is Err("boundary"),
  )
  assert_true(song.split_responses([2], inline=true) is Err("no_split"))
  assert_true(song.split_responses([0, 1, 2]) is Err("empty_part"))
  assert_true(song.split_responses([-1]) is Err("invalid_rows"))
  assert_eq(song.to_lrc(), before)
}

///|
test "response whitespace cuts preserve untouched long recognition windows" {
  guard @moonkara.from_lrc(
      "[00:00]呼ぶ <00:01>返す<00:02>\n[00:03]空\n[00:11]海",
    )
    is Ok(song) else {
    fail("import")
  }
  guard song.split_responses([0], inline=true) is Ok((a, b)) else {
    fail("split")
  }
  assert_eq(a.song.cues[0].text, "呼ぶ ")
  assert_eq(b.song.cues[0].text, "返す")
  assert_eq(a.song.window_end(1), Some(11000))
  assert_eq(a.song.window_end(2), Some(23000))
  assert_eq(a.song.cues[1].end_ms, 7000)
  assert_eq(b.song.stops[0], 3000)
}
