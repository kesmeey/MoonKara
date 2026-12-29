///|
test "compact tags import with BOM and offset, keep stops through edits and reloading" {
  guard @moonkara.from_lrc(
      "\u{FEFF}[0001.5]青空\r\n[0007.25] \r\n[0012.567]海\n[0015.000]\n[offset:100]",
    )
    is Ok(song) else {
    fail("compact")
  }
  assert_eq(song.cues.map(c => (c.start_ms, c.end_ms)), [
    (1400, 7150),
    (12467, 14900),
  ])
  assert_eq(song.timed_count(), 0)
  assert_eq(song.window_end(0), Some(7150))
  assert_eq(song.window_end(1), Some(14900))
  guard song.shift(100) is Some(moved) &&
    moved.mark_by_taps(0, [1600, 2400]) is Some(marked) else {
    fail("tap")
  }
  assert_true(marked.retime(0, 1, 2600, 7251) is None)
  assert_eq(marked.edge_range(0, 2).unwrap().1, 7250)
  guard @moonkara.from_lrc(marked.to_lrc()) is Ok(copy) else {
    fail("round trip")
  }
  assert_eq(copy.to_lrc(), marked.to_lrc())
  assert_eq(copy.window_end(0), Some(7250))
  assert_eq(copy.cues.length(), 2)
  assert_eq(copy.cues[1].end_ms, 15000)
}

///|
test "compact enhanced tags and explicit cutoffs respect chronology, parallel lines and malformed inputs" {
  guard @moonkara.from_lrc(
      "[00:10]遠く\n[0000.00]\n[0004.5]\n[0001.00]星<0002.0>空<0006.123>\n[00:01]夜\n[00:07]",
    )
    is Ok(song) else {
    fail("parallel")
  }
  assert_eq(song.cues.map(c => c.end_ms), [4500, 4500, 14000])
  assert_eq(song.to_lrc().split("[00:04.500]").count(), 2)
  for
    t in [
      "[2000]夜", "[0060.10]夜", "[0100.2222]夜", "[12.2]夜", "[00:01]夜<0002.5>空\n[0002.0]",
    ] {
    assert_true(@moonkara.from_lrc(t) is Err(_))
  }
}

///|
test "a stop between verses limits local realignment and cannot be consumed by either side" {
  guard @moonkara.from_lrc("[0000.00]あ\n[0000.25]\n[0005.00]い\n[0005.25]")
    is Ok(song) else {
    fail("source")
  }
  guard song.plan_blocks(0, 1, 0, 5250, 5250, {}) is Ok(job) else {
    fail("split")
  }
  for (a, id) in [(0, 1), (5000, 9)] {
    guard job.next_window() is Some(w) else { fail("window") }
    assert_eq((w.start_ms, w.end_ms), (a, a + 250))
    let labels = Array::make(12, 29)
    labels[1] = id
    assert_true(job.push_window(Some(singing_peaks(labels))) is Ok(_))
  }
  guard job.finish() is Ok(done) else { fail("finish") }
  assert_true(done.cues[0].end_ms <= 250)
  assert_eq(done.window_end(0), Some(250))
  assert_true(done.cues[1].start_ms >= 5000)
}

///|
test "Latin words enter the singing alphabet without losing case, spaces or Japanese marks" {
  guard @moonkara.from_lrc("[0000.00]あ Go　Ｈｉ！い") is Ok(song) else {
    fail("import")
  }
  let labels = singing_peaks([29, 1, 29, 7, 15, 29, 8, 9, 29, 9, 29, 29, 29])
  guard song.align_kana_report(0, 4240, labels, {}, singing=true)
    is Ok((timed, weak)) else {
    fail("mixed")
  }
  assert_eq(timed.cues[0].marks.map(m => m.text), [
    "あ ", "Go　", "Ｈｉ！", "い",
  ])
  assert_eq(weak, [])
  assert_eq(timed.cues[0].marks.map(m => m.text).join(""), song.cues[0].text)
  guard @moonkara.from_lrc("[00:00]Go") is Ok(word) else { fail("word") }
  assert_true(
    word.align_kana(
      0,
      1360,
      singing_peaks([29, 1, 29, 29]),
      { "Go": "あ" },
      singing=true,
    )
    is Ok(_),
  )
}

///|
test "a missing reading does not discard two good phrases or generate fake word times" {
  guard @moonkara.plan_plain("あ\n龘\nい", 405, {}) is Ok(plan) else {
    fail("plan")
  }
  let labels = Array::make(20, 29)
  labels[1] = 1
  labels[15] = 9
  assert_true(plan.push_window(Some(singing_peaks(labels))) is Ok(_))
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(result.timed_count(), 2)
  assert_true(result.cues[1].marks.is_empty())
  assert_eq(result.cues.map(c => c.text), ["あ", "龘", "い"])
  assert_true(result.cues[0].end_ms <= result.cues[1].start_ms)
  assert_true(result.cues[1].end_ms <= result.cues[2].start_ms)
  guard @moonkara.from_lrc(result.to_lrc()) is Ok(other) else {
    fail("roundtrip")
  }
  assert_eq(other.to_ass(), result.to_ass())
}

///|
test "a row of neighbouring 20 ms acoustic peaks is decongested and flagged" {
  guard @moonkara.from_lrc("[00:00]あいうえ") is Ok(song) else {
    fail("draft")
  }
  let labels = singing_peaks([29, 1, 9, 21, 5, 29, 29, 29, 29, 29, 29, 29])
  guard song.align_kana_report(0, 3920, labels, {}, singing=true)
    is Ok((timed, flags)) else {
    fail("timing")
  }
  let cue = timed.cues[0]
  assert_eq(cue.marks[0].start_ms, 32)
  for i, m in cue.marks {
    assert_true(cue.unit_end(i) - m.start_ms >= 40)
  }
  assert_eq(flags, [1, 2, 3])
  guard @moonkara.from_lrc("[00:00]あ<00:00.020>い<00:00.100>") is Ok(manual) else {
    fail("manual")
  }
  assert_eq(manual.cues[0].marks[1].start_ms, 20)
}

///|
test "unmarked and estimated regions can be retried without overriding other marks" {
  guard @moonkara.from_lrc("[00:00]あ<00:00.5>\n[00:01]い<00:01.2>")
    is Ok(song) else {
    fail("song")
  }
  let samples = singing_peaks([29, 29, 9, 29, 29, 29, 29, 29])
  assert_true(
    song.align_kana_report(1, 2640, samples, {}, singing=true)
    is Err("already_timed"),
  )
  guard song.align_kana_report(
      1,
      2640,
      samples,
      {},
      singing=true,
      retry_estimate=true,
    )
    is Ok((updated, _)) else {
    fail("retry")
  }
  assert_true(updated.same_timing(song, 0))
  assert_eq(updated.cues[1].marks[0].start_ms, 1052)
}

///|
test "compact tags do not consume a bracketed annotation and bare markers survive replacement" {
  guard @moonkara.from_lrc("[0012.34][合唱]海\n[0017.56]\n[0020.0]空")
    is Ok(song) else {
    fail("import")
  }
  assert_eq(song.cues[0].text, "[合唱]海")
  guard song.replace_text("海", "星") is Ok((edited, _)) else {
    fail("replace")
  }
  assert_true(edited.to_lrc().contains("[00:17.560]\n"))
  assert_eq(edited.window_end(0), Some(17560))
}
