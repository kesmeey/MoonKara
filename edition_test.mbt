///|
/// Every synthetic letter is a single winning frame, separated by blanks.
/// Frame spacing varies across performances so naive timestamp copying fails.
fn edition_phrase(
  frames : Array[Int32],
  start : Int32,
  letters : Array[Int32],
  stride~ : Int32 = 3,
) -> Unit {
  for i, id in letters {
    frames[start + i * stride] = id
  }
}

///|
fn edition_result(
  lyrics : String,
  frames : Array[Int32],
  notes~ : @reading.Notes = @reading.empty_notes(),
) -> @moonkara.Edition raise {
  guard @moonkara.from_lrc(lyrics) is Ok(song) else { fail("import") }
  guard song.plan_edition(frames.length() * 20 + 5, {}, notes~) is Ok(plan) else {
    fail("plan")
  }
  while plan.next_window() is Some(window) {
    let first = window.start_ms / 20
    let count = 1 + (window.end_ms - window.start_ms - 25) / 20
    let labels = frames[first:first + count].to_owned()
    guard plan.push_window(Some(singing_peaks(labels))) is Ok(_) else {
      fail("inference")
    }
  }
  guard plan.finish() is Ok(result) else { fail("finish") }
  result
}

///|
test "edition matches nonuniform shifts on both sides of a missing verse" {
  let frames = Array::make(460, 29)
  edition_phrase(frames, 22, [1, 9, 21, 5, 15])
  edition_phrase(frames, 362, [11, 1, 11, 9, 11, 21, 11, 5, 11, 15])
  let result = edition_result(
    "[00:02]あいうえお\n[00:03]つきのよる\n[00:04]かきくけこ", frames,
  )
  assert_eq(result.placements.map(p => p.row), [0, 2])
  assert_eq(result.placements.map(p => p.cue.marks[0].start_ms), [452, 7252])
  assert_eq(result.placements.map(p => p.cue.marks.length()), [5, 5])
  assert_eq(result.placements.map(p => p.cue.text), [
    "あいうえお", "かきくけこ",
  ])
  assert_true(result.placements.all(p => !p.reprise && p.score >= 90))
  assert_eq(result.peaks.length(), 15)
}

///|
test "reprise is retimed against a second rendition and short matches are not copied" {
  let frames = Array::make(405, 29)
  let chorus = [20, 1, 19, 15, 18, 1, 14, 1, 13, 9, 14, 5]
  let short = [1, 9, 21, 5, 15]
  edition_phrase(frames, 20, chorus)
  edition_phrase(frames, 100, short)
  edition_phrase(frames, 180, chorus, stride=5)
  edition_phrase(frames, 300, short)
  let result = edition_result(
    "[00:00.300]たそらなみね\n[00:01.900]あいうえお", frames,
  )
  let repeated = result.placements.filter(p => p.row == 0)
  assert_eq(repeated.length(), 2)
  assert_eq(repeated.filter(p => p.reprise).length(), 1)
  assert_eq(repeated.map(p => p.cue.marks[0].start_ms), [412, 3612])
  assert_eq(
    repeated.map(p => p.cue.marks[1].start_ms - p.cue.marks[0].start_ms),
    [120, 200],
  )
  assert_eq(result.placements.filter(p => p.row == 1).length(), 1)
}

///|
test "edition ignores protected rows and any sound inside their display window" {
  let frames = Array::make(240, 29)
  edition_phrase(frames, 20, [11, 1, 11, 9, 11, 21, 11, 5, 11, 15])
  edition_phrase(frames, 90, [1, 9, 21, 5, 15])
  let notes : @reading.Notes = { pins: [], locked: [0], }
  let result = edition_result(
    "[00:01]かきくけこ<00:03>\n[00:04]あいうえお",
    frames,
    notes~,
  )
  assert_true(result.placements.is_empty())
  assert_eq(result.peaks.length(), 15)
}

///|
test "a local reading can locate a line even when adjacent lyrics are unreadable" {
  let frames = Array::make(90, 29)
  edition_phrase(frames, 30, [1, 9, 21, 5, 15])
  let notes : @reading.Notes = {
    pins: [{ row: 1, at: 0, word: "空", kana: "あいうえお", }],
    locked: [],
  }
  let result = edition_result("[00:00]龘\n[00:01]空", frames, notes~)
  assert_eq(result.placements.map(p => p.row), [1])
  assert_eq(result.placements[0].cue.marks[0].text, "空")
  assert_eq(result.placements[0].cue.marks[0].start_ms, 612)
}

///|
test "edition carries phonemes across the ten-second boundary without duplicate peaks" {
  let frames = Array::make(763, 29)
  edition_phrase(frames, 494, [1, 9, 21, 5, 15])
  let result = edition_result("[00:02]あいうえお", frames)
  assert_eq(result.peaks, [9892, 9952, 10012, 10072, 10132])
  assert_eq(result.placements.length(), 1)
  assert_eq(result.placements[0].cue.marks.map(m => m.start_ms), result.peaks)
}

///|
test "edition validates requests and distinguishes incomplete data from silence" {
  guard @moonkara.from_lrc("[00:01]あいうえお") is Ok(song) else {
    fail("import")
  }
  assert_true(song.plan_edition(24, {}) is Err(Insufficient(0)))
  assert_true(song.plan_edition(600001, {}) is Err(TooLarge))
  guard song.plan_edition(1605, {}) is Ok(plan) else { fail("plan") }
  assert_true(plan.finish() is Err(InvalidFrames))
  assert_true(plan.push_window(Some(singing_peaks([1]))) is Err(InvalidFrames))
  assert_true(plan.push_window(None) is Ok(_))
  assert_true(plan.push_window(None) is Err(InvalidFrames))
  guard plan.finish() is Ok(result) else { fail("silent") }
  assert_true(result.placements.is_empty() && result.peaks.is_empty())
}

///|
test "consecutive reprise and verse do not collide on their inference margins" {
  let frames = Array::make(190, 29)
  let chorus = [20, 1, 19, 15, 18, 1, 14, 1, 13, 9, 14, 5]
  edition_phrase(frames, 20, chorus)
  edition_phrase(frames, 100, [1, 9, 21, 5, 15])
  edition_phrase(frames, 118, chorus)
  let result = edition_result(
    "[00:00.300]たそらなみね\n[00:01.900]あいうえお", frames,
  )
  assert_eq(result.placements.map(p => p.row), [0, 1, 0])
  let last = result.placements[2]
  assert_true(last.reprise)
  assert_eq(last.cue.marks[0].start_ms, 2372)
  assert_true(result.placements[1].cue.end_ms <= last.cue.start_ms)
}

///|
test "a chorus already written twice consumes both occurrences without adding extras" {
  let frames = Array::make(300, 29)
  let chorus = [20, 1, 19, 15, 18, 1, 14, 1, 13, 9, 14, 5]
  edition_phrase(frames, 18, chorus)
  edition_phrase(frames, 192, chorus)
  let result = edition_result(
    "[00:01]たそらなみね\n[00:04]たそらなみね", frames,
  )
  assert_eq(result.placements.map(p => p.row), [0, 1])
  assert_true(result.placements.all(p => !p.reprise))
  assert_eq(result.placements.map(p => p.cue.marks[0].start_ms), [372, 3852])
}

///|
test "only real voiced peaks remain when an overlapping second window follows a silent one" {
  guard @moonkara.from_lrc("[00:00]あいうえお") is Ok(song) else {
    fail("import")
  }
  guard song.plan_edition(14005, {}) is Ok(plan) else { fail("plan") }
  assert_true(plan.push_window(None) is Ok(_))
  guard plan.next_window() is Some(window) else { fail("next") }
  let labels = Array::make(1 + (window.end_ms - window.start_ms - 25) / 20, 29)
  // This word falls entirely inside the overlap already declared silent.
  edition_phrase(labels, 5, [1, 9, 21, 5, 15])
  edition_phrase(labels, window.skip + 10, [1, 9, 21, 5, 15])
  assert_true(plan.push_window(Some(singing_peaks(labels))) is Ok(_))
  guard plan.finish() is Ok(result) else { fail("finish") }
  assert_eq(result.peaks, [10212, 10272, 10332, 10392, 10452])
  assert_eq(result.placements.length(), 1)
  assert_eq(result.placements[0].cue.marks[0].start_ms, 10212)
}

///|
test "crowded onsets prevent a reprise that would truncate the last unit" {
  let frames = Array::make(190, 29)
  let chorus = [20, 1, 19, 15, 18, 1, 14, 1, 13, 9, 14, 5]
  edition_phrase(frames, 20, chorus)
  // The five consecutive frames require timing repair before the cutoff.
  // Their last unit cannot finish before the next chorus starts.
  edition_phrase(frames, 100, [1, 9, 21, 5, 15], stride=1)
  edition_phrase(frames, 106, chorus)
  let result = edition_result(
    "[00:00.300]たそらなみね\n[00:01.900]あいうえお", frames,
  )
  assert_eq(result.placements.map(p => p.row), [0, 1])
  assert_true(result.placements.all(p => !p.reprise))
}

///|
test "a distant earlier vocal fragment cannot move the lyric across a rest" {
  let frames = Array::make(460, 29)
  edition_phrase(frames, 10, [11, 1])
  edition_phrase(frames, 300, [
    11, 9, 11, 21, 11, 5, 11, 15, 14, 1, 14, 9, 14, 21, 14, 5,
  ])
  let result = edition_result("[00:01]かきくけこなにぬね", frames)
  guard result.placements.get(0) is Some(match_) else { fail("location") }
  assert_true(match_.cue.start_ms > 5400)
  assert_eq(match_.cue.text, "かきくけこなにぬね")
}

///|
test "partial dictionary readings preserve the exact label and flag the merged unit" {
  let frames = Array::make(150, 29)
  edition_phrase(frames, 25, [
    11, 1, 11, 9, 11, 21, 11, 5, 11, 15, 14, 1, 14, 9, 14, 21,
  ])
  let result = edition_result("[00:00]かきくけ龘こなにぬ", frames)
  guard result.placements.get(0) is Some(p) else { fail("partial reading") }
  assert_true(p.partial_reading)
  assert_true(p.weak.contains(3))
  assert_eq(p.cue.marks.map(x => x.text).join(""), p.cue.text)
}
