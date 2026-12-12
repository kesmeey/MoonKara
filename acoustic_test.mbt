///|
fn peaks(labels : Array[Int32]) -> FixedArray[Float] {
  FixedArray::makei(labels.length() * 85, i => {
    Float::from_int(if labels[i / 85] == i % 85 { 6 } else { -6 })
  })
}

///|
test "acoustic windows respect the next distinct start, long lines and numeric limits" {
  guard @moonkara.from_lrc(
      "[00:01]雪\n[00:01]星\n[00:07]光\n[00:35]空\n[35791:23.646]風",
    )
    is Ok(song) else {
    fail("import")
  }
  assert_eq(song.window_end(0), Some(7000))
  assert_eq(song.window_end(1), Some(7000))
  assert_eq(song.window_end(2), Some(19000))
  assert_eq(song.window_end(3), Some(47000))
  assert_eq(song.window_end(4), Some(2147483647))
  assert_eq(song.window_end(5), None)
}

///|
test "map kana model frames to compounds with punctuation, clip audio and retain prior marks" {
  guard @moonkara.from_lrc("[00:01]「夜空」に。\n[00:02.0]空<00:02.4>")
    is Ok(song) else {
    fail("import")
  }
  // よ・ぞ・ら・に in the 85-label vocabulary, with blank frames.
  let scores = peaks([0, 74, 32, 75, 0, 45, 0])
  let n = 400 + 6 * 320
  guard song.align_kana(0, n, scores, {}) is Ok(updated) else {
    fail("mapping")
  }
  assert_eq(updated.cues[0].marks.map(m => m.text), ["「夜空」", "に。"])
  assert_eq(updated.cues[0].marks.map(m => m.start_ms), [1032, 1112])
  assert_eq(updated.cues[0].end_ms, 1145)
  assert_eq(song.timed_count(), 1)
  assert_eq(updated.timed_count(), 2)
  assert_true(updated.align_kana(0, n, scores, {}) is Err("already_timed"))
  assert_true(song.align_kana(1, n, scores, {}) is Err("already_timed"))
  guard @moonkara.from_lrc(updated.to_lrc()) is Ok(copy) else {
    fail("reimport")
  }
  assert_eq(copy.to_ass(), updated.to_ass())
}

///|
test "reject low evidence, invalid windows and unmapped words, accept corrected readings" {
  guard @moonkara.from_lrc("[0:00]凪\n[0:02]なぎ") is Ok(song) else {
    fail("import")
  }
  let n = 1360
  let scores = peaks([0, 44, 16, 0])
  assert_true(song.align_kana(-1, n, scores, {}) is Err("invalid_row"))
  assert_true(song.align_kana(0, n, scores, {}) is Err("unknown_word"))
  assert_true(song.align_kana(0, n, scores, { "凪": "なぎ" }) is Ok(_))
  assert_true(
    song.align_kana(1, n, peaks([0, 0, 0, 0]), {}) is Err("weak_audio"),
  )
  assert_true(song.align_kana(1, 300, scores, {}) is Err("invalid_samples"))
  assert_true(song.align_kana(1, n, peaks([0]), {}) is Err("invalid_scores"))
}
