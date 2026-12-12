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

///|
fn singing_peaks(labels : Array[Int32]) -> FixedArray[Float] {
  FixedArray::makei(labels.length() * 32, i => {
    Float::from_int(if labels[i / 32] == i % 32 { 6 } else { -6 })
  })
}

///|
test "singing uses Latin labels, both gaps, small tsu and adjacent repeated vowels" {
  guard @moonkara.from_lrc("[00:01]「きっと」あー。\n[00:02]空")
    is Ok(song) else {
    fail("import")
  }
  // k i t [blank] t o [word boundary] a [blank] a
  let scores = singing_peaks([29, 11, 9, 20, 29, 20, 15, 0, 1, 29, 1, 29])
  let n = 400 + 11 * 320
  guard song.align_kana(0, n, scores, {}, singing=true) is Ok(timed) else {
    fail("missing singing alignment")
  }
  let cue = timed.cues[0]
  assert_eq(cue.marks.map(m => m.text), [
    "「き", "っ", "と」", "あ", "ー。",
  ])
  assert_eq(cue.marks.map(m => m.start_ms), [1032, 1072, 1112, 1172, 1212])
  assert_eq(cue.end_ms, 1245)
  assert_true(song.align_kana(0, n, scores, {}) is Err("invalid_scores"))
  assert_true(
    timed.align_kana(0, n, scores, {}, singing=true) is Err("already_timed"),
  )
  assert_eq(song.timed_count(), 0)
}

///|
test "singing keeps compounds, rejects weak evidence and respects custom readings" {
  guard @moonkara.from_lrc("[00:00]明日へ\n[00:02]ー\n[00:03]っ")
    is Ok(song) else {
    fail("import")
  }
  let words = { "明日": "あす", "へ": "え" }
  let scores = singing_peaks([29, 1, 19, 21, 0, 5, 29])
  let n = 400 + 6 * 320
  guard song.align_kana(0, n, scores, words, singing=true) is Ok(timed) else {
    fail("singing")
  }
  assert_eq(timed.cues[0].marks.map(m => (m.text, m.start_ms)), [
    ("明日", 32),
    ("へ", 112),
  ])
  for gap in [0, 29] {
    let silence = singing_peaks(Array::make(7, gap))
    assert_true(
      song.align_kana(0, n, silence, words, singing=true) is Err("weak_audio"),
    )
  }
  for row in [1, 2] {
    assert_true(
      song.align_kana(row, n, scores, words, singing=true)
      is Err("unknown_word"),
    )
  }
}
