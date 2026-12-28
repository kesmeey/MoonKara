///|
test "only weak crowded boundaries borrow repeat timing and the clock stays local" {
  guard @moonkara.from_lrc(
      "[00:00]か<00:00.4>ら<00:00.7>ん<00:01>\n[00:02]か<00:02.02>ら<00:02.05>ん<00:03>",
    )
    is Ok(song) else {
    fail("fixture")
  }
  let weak = [(1, 1), (1, 2)]
  let (fixed, n) = song.repair_phrases(weak, { pins: [], locked: [0], }, None)
  assert_eq(n, 2)
  assert_true(fixed.same_timing(song, 0))
  assert_eq(fixed.cues[1].marks.map(m => m.start_ms), [2000, 2400, 2700])
  assert_eq(fixed.cues[1].end_ms, 3000)
  assert_eq(song.repair_phrases(weak, { pins: [], locked: [1], }, None).1, 0)
  let silent : @audio.Envelope = {
    duration_ms: 3000,
    energy: Array::makei(300, i => if i > 225 && i < 275 { 0.0 } else { 0.4 }),
  }
  assert_eq(
    song.repair_phrases(weak, { pins: [], locked: [], }, Some(silent)).1,
    0,
  )
  assert_eq(song.repair_phrases([], { pins: [], locked: [], }, None).1, 0)
}

///|
test "no rhythm transfer between different readings or very different tempi" {
  guard @moonkara.from_lrc(
      "[00:00]明日<00:00.9>へ<00:01>\n[00:02]明日<00:02.34>へ<00:03>\n[00:04]明日<00:04.4>へ<00:07>",
    )
    is Ok(song) else {
    fail("import")
  }
  let pin : @reading.Pin = { row: 1, at: 0, word: "明日", kana: "あす", }
  assert_eq(
    song.repair_phrases(
      [(1, 1)],
      { pins: [pin], locked: [], },
      None,
      force=true,
    ).1,
    0,
  )
  assert_eq(
    song.repair_phrases([(2, 1)], @reading.empty_notes(), None, force=true).1,
    0,
  )
}

///|
test "long phrase uses local interpolation but never moves a trusted mark" {
  guard @moonkara.from_lrc(
      "[00:01]か<00:01.29>ら<00:01.31>ん<00:01.33>か<00:02>ら<00:02.2>ん<00:03>",
    )
    is Ok(song) else {
    fail("import")
  }
  let (s, n) = song.repair_phrases(
    [(0, 2), (0, 3)],
    @reading.empty_notes(),
    None,
  )
  assert_eq(n, 2)
  assert_eq(s.cues[0].marks.map(m => m.start_ms), [
    1000, 1290, 1526, 1763, 2000, 2200,
  ])
}

///|
test "split recognition around a protected line with no shared evidence or partial writes" {
  guard @moonkara.from_lrc(
      "[00:00]あ\n[00:00.225]い<00:00.45>\n[00:00.450]あ",
    )
    is Ok(song) else {
    fail("fixture")
  }
  let notes : @reading.Notes = { pins: [], locked: [1], }
  guard song.plan_blocks(0, 2, 0, 675, 675, {}, notes~) is Ok(job) else {
    fail("blocks")
  }
  for expected in [0, 450] {
    guard job.next_window() is Some(w) else { fail("window") }
    assert_eq((w.start_ms, w.end_ms), (expected, expected + 225))
    assert_true(
      job.push_window(
        Some(singing_peaks([29, 1, 1, 29, 29, 29, 29, 29, 29, 29, 29])),
      )
      is Ok(_),
    )
  }
  assert_true(job.next_window() is None)
  guard job.finish() is Ok(result) else { fail("finish") }
  assert_true(result.same_timing(song, 1))
  assert_eq(result.timed_count(), 3)
  assert_eq(song.timed_count(), 1)
  assert_true(
    song.plan_blocks(1, 1, 225, 450, 675, {}, notes~) is Err(Range("locked")),
  )
}

///|
test "a weak onset inside silence snaps forward to the new vocal activity" {
  guard @moonkara.from_lrc("[00:00]か<00:00.3>ら<00:01.1>ん<00:01.4>")
    is Ok(song) else {
    fail("import")
  }
  let audio : @audio.Envelope = {
    duration_ms: 1400,
    energy: Array::makei(140, i => if i >= 28 && i < 73 { 0.0 } else { 0.35 }),
  }
  let (result, n) = song.repair_phrases(
    [(0, 1)],
    @reading.empty_notes(),
    Some(audio),
  )
  assert_eq(n, 1)
  assert_eq(result.cues[0].marks[1].start_ms, 730)
  assert_eq(result.cues[0].marks[2].start_ms, 1100)
}
