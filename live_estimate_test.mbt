///|
test "live fallback keeps the draft valleys and the original display anchor" {
  guard @moonkara.from_lrc("[00:01]きょう。\n[00:02]空") is Ok(song) else {
    fail("import")
  }
  let signal : @audio.Envelope = {
    duration_ms: 2000,
    energy: Array::makei(200, i => {
      if i == 139 || i == 140 {
        0.06
      } else if i >= 110 && i < 190 {
        0.4
      } else {
        0.0
      }
    }),
  }
  guard song.live_estimate(0, Some(signal)) is Some(cue) else {
    fail("energy draft")
  }
  let draft = song.draft(signal).project.cues[0]
  assert_eq(cue.start_ms, 1000)
  assert_eq(cue.marks.map(m => m.text), ["きょ", "う。"])
  assert_eq(cue.marks.map(m => m.start_ms), draft.marks.map(m => m.start_ms))
  assert_eq(cue.end_ms, 1900)
  assert_eq(song.timed_count(), 0)
}

///|
test "live fallback divides a flat vocal plateau and preserves a bare stop" {
  guard @moonkara.from_lrc("[00:00]月の光\n[00:01]\n[00:02]灯") is Ok(song) else {
    fail("import")
  }
  let signal : @audio.Envelope = {
    duration_ms: 2000,
    energy: Array::makei(200, i => if i >= 10 && i < 70 { 0.5 } else { 0.0 }),
  }
  guard song.live_estimate(0, Some(signal)) is Some(cue) &&
    song.use_live(0, { cue, score: 0, weak: [], }) is Some(updated) else {
    fail("plateau")
  }
  assert_eq(cue.marks.map(m => m.start_ms), [100, 300, 500])
  assert_eq(cue.end_ms, 1000)
  assert_eq(updated.stops.get(0), Some(1000))
  assert_true(updated.to_ass().contains("{\\kf20}月"))
  assert_true(updated.live_estimate(0, None) is None)
}

///|
test "live fallback keeps every display unit even with silent or absent audio" {
  guard @moonkara.from_lrc("[00:00]花 don't go! 我\n[00:01.003]空")
    is Ok(song) else {
    fail("import")
  }
  let silent : @audio.Envelope = {
    duration_ms: 800,
    energy: Array::make(80, 0.0),
  }
  guard song.live_estimate(0, None) is Some(full) &&
    song.live_estimate(0, Some(silent)) is Some(clipped) else {
    fail("fallback")
  }
  assert_eq(full.marks.map(m => m.text), ["花 ", "don't ", "go! ", "我"])
  assert_eq(full.marks.map(m => m.start_ms), [0, 250, 501, 752])
  assert_eq(full.end_ms, 1003)
  assert_eq(clipped.marks.map(m => m.start_ms), [0, 200, 400, 600])
  assert_eq(clipped.end_ms, 800)
  assert_true(song.live_estimate(1, Some(silent)) is None)
}

///|
test "live fallback refuses impossible rows and accepts exact minimum spacing" {
  guard @moonkara.from_lrc("[00:00]空へ\n[00:00.079]星空\n[00:00.159]風")
    is Ok(song) else {
    fail("import")
  }
  assert_true(song.live_estimate(-1, None) is None)
  assert_true(song.live_estimate(3, None) is None)
  assert_true(song.live_estimate(0, None) is None)
  guard song.live_estimate(1, None) is Some(cue) else {
    fail("minimum duration")
  }
  assert_eq(cue.marks.map(m => m.start_ms), [79, 119])
  assert_eq(cue.end_ms, 159)
}
