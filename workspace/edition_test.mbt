///|
fn edition_session(raw : String) -> @workspace.Session raise {
  guard @moonkara.from_lrc(raw) is Ok(song) else { fail("source") }
  { ..example_session(), song, row: 0, unit: 0, }
}

///|
test "an edition can move, split, copy and reorder without moving a lock or dropping evidence" {
  let s = edition_session(
    "[00:01]夜空 星月\n[00:06]\n[00:08]花<00:09>\n[00:10]海<00:11>",
  )
  let session = {
    ..s,
    notes: {
      pins: [{ row: 0, at: 3, word: "星", kana: "ほし", }],
      locked: [1],
    },
    evidence: { weak: [(1, 0)], estimated: [2], },
    row: 1,
  }
  let before = session.encode()
  let new_take = edition_session(
    "[00:02]夜空 <00:03>星月<00:04>\n[00:12]夜空 <00:14>星<00:15>月<00:16>",
  )
  let cut : @moonkara.PauseSplit = {
    row: 0,
    at: 3,
    left_end_ms: 13000,
    right_start_ms: 13900,
    gap_ms: 900,
  }
  guard session.apply_edition(
      [(0, new_take.song.cues[1], [1, 2])],
      [(0, new_take.song.cues[0], [0])],
      [cut],
    )
    is Ok(r) else {
    fail("apply")
  }
  assert_eq(r.song.cues.map(c => c.text), [
    "夜空 星月", "花", "海", "夜空", "星月",
  ])
  assert_eq(r.song.cues.map(c => c.start_ms), [2000, 8000, 10000, 12000, 13900])
  assert_eq(r.song.stops.get(3), Some(13000))
  assert_eq(r.song.stops.get(4), Some(16000))
  assert_eq(r.song.cues[4].marks[0].start_ms, 14000)
  assert_eq(r.notes.pins.map(p => (p.row, p.at)), [(0, 3), (4, 0)])
  assert_eq(r.notes.locked, [1])
  assert_eq(r.evidence.estimated, [2])
  assert_eq(r.evidence.weak, [(0, 0), (1, 0), (4, 0), (4, 1)])
  assert_eq(session.encode(), before)
  guard @workspace.decode(r.encode()) is Ok((loaded, _)) else { fail("reopen") }
  assert_eq(loaded.encode(), r.encode())
}

///|
test "split at a leading space preserves pin, weak mark, estimated status and selected unit" {
  let s = edition_session("[00:01]朝<00:02>日<00:04> 星<00:05>空<00:06>")
  let song = {
    ..s,
    unit: 2,
    notes: {
      pins: [{ row: 0, at: 3, word: "星", kana: "ほし", }],
      locked: [],
    },
    evidence: { weak: [(0, 1), (0, 2)], estimated: [0], },
  }
  let cut : @moonkara.PauseSplit = {
    row: 0,
    at: 2,
    left_end_ms: 3000,
    right_start_ms: 4000,
    gap_ms: 1000,
  }
  guard song.apply_edition([], [], [cut]) is Ok(r) else { fail("apply") }
  assert_eq(r.song.cues.map(c => c.text), ["朝日", "星空"])
  assert_eq((r.row, r.unit), (1, 0))
  assert_eq(r.notes.pins.map(p => (p.row, p.at)), [(1, 0)])
  assert_eq(r.evidence.weak, [(0, 1), (1, 0)])
  assert_eq(r.evidence.estimated, [0, 1])
  assert_true(@workspace.decode(r.encode()) is Ok(_))
}

///|
test "untimed pause can be found after four seconds, implicit neighbours remain bounded" {
  let s = edition_session("[00:00]海\n[00:03]夜空 星月\n[00:13]夕日")
  let cut : @moonkara.PauseSplit = {
    row: 1,
    at: 3,
    left_end_ms: 8000,
    right_start_ms: 9000,
    gap_ms: 1000,
  }
  guard s.apply_edition([], [], [cut]) is Ok(r) else { fail("apply") }
  assert_eq(r.song.cues.map(c => c.end_ms), [3000, 8000, 13000, 17000])
  let other = edition_session(
    "[00:02]夕日<00:03>\n[00:22]夜空 星月<00:23>",
  )
  guard s.apply_edition(
      [(2, other.song.cues[0], []), (1, other.song.cues[1], [])],
      [],
      [],
    )
    is Ok(shorter) else {
    fail("implicit end")
  }
  assert_eq(shorter.song.cues[0].end_ms, 2000)
  guard s.apply_edition([(1, other.song.cues[1], [])], [], []) is Ok(longer) else {
    fail("stop retained")
  }
  assert_eq(longer.song.stops.get(0), Some(3000))
}

///|
test "edition rejects stale inputs, drift into locks and new collisions atomically" {
  let s = edition_session("[00:01]朝<00:03>日<00:04>\n[00:05]空<00:06>")
  let song = {
    ..s,
    notes: {
      pins: [{ row: 0, at: 0, word: "朝日", kana: "あさひ", }],
      locked: [1],
    },
  }
  let take = edition_session("[00:03]朝日<00:06>\n[00:10]朝日<00:11>")
  let before = song.encode()
  let a = take.song.cues[0]
  let b = take.song.cues[1]
  let cut : @moonkara.PauseSplit = {
    row: 0,
    at: 1,
    left_end_ms: 1800,
    right_start_ms: 2700,
    gap_ms: 900,
  }
  assert_true(song.apply_edition([], [], [cut]) is Err("pin"))
  assert_true(song.apply_edition([(0, a, [])], [], []) is Err("overlap"))
  assert_true(song.apply_edition([(1, a, [])], [], []) is Err("locked"))
  assert_true(
    song.apply_edition([(0, b, []), (0, a, [])], [], []) is Err("duplicate"),
  )
  assert_true(
    song.apply_edition([], [(0, b, []), (0, b, [])], []) is Err("overlap"),
  )
  assert_true(
    song.apply_edition([(0, song.song.cues[1], [])], [], []) is Err("text"),
  )
  assert_true(song.apply_edition([], [(0, b, [9])], []) is Err(_))
  assert_true(
    song.apply_edition([], [], [{ ..cut, row: 999, }]) is Err("split"),
  )
  assert_eq(song.encode(), before)
}

///|
test "a new occurrence cannot shorten an implicitly timed locked lyric" {
  let s = edition_session("[00:01]ここに\n[00:08]ほし<00:09>")
  let session = { ..s, notes: { ..s.notes, locked: [0], }, }
  let other = edition_session("[00:03]ほし<00:04>")
  let extra = [(1, other.song.cues[0], [])]
  assert_true(session.apply_edition([], extra, []) is Err(_))
  assert_eq(session.song.cues[0].end_ms, 5000)
}
