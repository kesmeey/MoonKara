///|
fn pause_signal(
  frames : Int32,
  rests : Array[(Int32, Int32)],
) -> @audio.Envelope {
  {
    duration_ms: frames * 10,
    energy: Array::makei(frames, i => {
      if rests.any(g => g.0 <= i && i < g.1) {
        0.001
      } else {
        0.24
      }
    }),
  }
}

///|
test "plain line scans past four seconds and survives a click in a long rest" {
  guard @moonkara.from_lrc(
      "[00:01]蒼い春の空　遠い夏の雲\n[00:12]次の歌",
    )
    is Ok(s) else {
    fail("lyrics")
  }
  let v = pause_signal(1200, [(580, 730)])
  v.energy[652] = 1.0
  let before = s.to_lrc()
  let found = s.pause_splits(v)
  assert_eq(found.length(), 1)
  let p = found[0]
  assert_eq(
    (p.row, p.at, p.left_end_ms, p.right_start_ms, p.gap_ms),
    (0, 6, 5800, 7300, 1500),
  )
  assert_eq(s.to_lrc(), before)
  let notes = { ..@reading.empty_notes(), locked: [0], }
  assert_true(s.pause_splits(v, notes~).is_empty())
}

///|
test "marked split uses the next mark and preserves leading or trailing space" {
  let v = pause_signal(600, [(250, 340)])
  for
    (first, second, cut) in [
      ("遠くへ ", "歩こう", 4),
      ("遠くへ", " 歩こう", 3),
    ] {
    let words = "[00:00]<00:00>\{first}<00:03.32>\{second}<00:06>"
    guard @moonkara.from_lrc(words) is Ok(s) else { fail("lyrics") }
    let p = s.pause_splits(v)
    assert_eq(p.length(), 1)
    assert_eq(
      (p[0].at, p[0].left_end_ms, p[0].right_start_ms, p[0].gap_ms),
      (cut, 2500, 3320, 820),
    )
  }
  // The voice resumes in the middle of a single timed word.
  guard @moonkara.from_lrc("[00:00]<00:00>遠くへ 歩こう<00:06>") is Ok(s) else {
    fail("line")
  }
  assert_true(s.pause_splits(v).is_empty())
}

///|
test "split remains at UTF-16 unit boundaries and avoids pinned readings" {
  let v = pause_signal(600, [(250, 350)])
  guard @moonkara.from_lrc("[00:00]🌙夜空の 星を見て") is Ok(s) else {
    fail("lyrics")
  }
  let proposals = s.pause_splits(v)
  assert_eq(proposals.length(), 1)
  assert_eq(proposals[0].at, 6)
  let pin : @reading.Pin = {
    row: 0,
    at: 4,
    word: "の 星",
    kana: "のほし",
  }
  let notes : @reading.Notes = { pins: [pin], locked: [], }
  assert_true(s.pause_splits(v, notes~).is_empty())
}

///|
test "proper word boundaries for unspaced kana and Latin contractions" {
  let v = pause_signal(600, [(255, 345)])
  for
    (text, at) in [
      ("きょうのそらを", 4),
      ("we don't sing alone", 9),
      ("星は光る、声は響く", 5),
    ] {
    guard @moonkara.from_lrc("[00:00]" + text) is Ok(s) else { fail("lyrics") }
    let proposals = s.pause_splits(v)
    assert_eq(proposals.length(), 1)
    assert_eq(proposals[0].at, at)
  }
  guard @moonkara.from_lrc("[00:00]<00:00>we don<00:03.45>'t sing alone<00:06>")
    is Ok(s) else {
    fail("line")
  }
  assert_true(s.pause_splits(v).is_empty())
}

///|
test "no rest for shallow dips, breaths, trailing silence, bad inputs or short words" {
  guard @moonkara.from_lrc("[00:00]春の空 夏の風") is Ok(s) else {
    fail("lyrics")
  }
  for
    rests in [
      [],
      [(0, 125)],
      [(220, 264)],
      [(140, 600)],
      [(0, 600)],
      [(0, 280), (340, 600)],
    ] {
    assert_true(s.pause_splits(pause_signal(600, rests)).is_empty())
  }
  let v = pause_signal(600, [(210, 340)])
  assert_true(s.pause_splits({ ..v, duration_ms: 5900, }).is_empty())
  v.energy[7] = -0.5
  assert_true(s.pause_splits(v).is_empty())
  let flat : @audio.Envelope = {
    duration_ms: 6000,
    energy: Array::makei(600, i => if i > 200 && i < 400 { 0.08 } else { 0.4 }),
  }
  assert_true(s.pause_splits(flat).is_empty())
  for
    body in [
      "月 星", "遠くまで 歩くよ\n[00:02]", "空高く 歌おう\n[00:00]風に乗る 光だよ",
    ] {
    guard @moonkara.from_lrc("[00:00]" + body) is Ok(t) else { fail("line") }
    assert_true(t.pause_splits(pause_signal(600, [(210, 340)])).is_empty())
  }
}

///|
test "only one proposal per line, with original row coordinates" {
  guard @moonkara.from_lrc(
      "[00:00]春の空 夏の風 秋の雲\n[00:08]花の音 鳥の声",
    )
    is Ok(s) else {
    fail("lyrics")
  }
  let v = pause_signal(1400, [(200, 260), (460, 600), (1050, 1150)])
  let items = s.pause_splits(v)
  assert_eq(items.map(p => (p.row, p.at, p.gap_ms)), [
    (0, 8, 1400),
    (1, 4, 1000),
  ])
}
