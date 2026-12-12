///|
test "draft a plain line, preserve a marked line and skip a silent line" {
  let lyrics =
    #|[00:01]きょう。
    #|[00:02]<00:02.100>光<00:02.900>
    #|[00:03]帰ろう
  guard @moonkara.from_lrc(lyrics) is Ok(song) else { fail("import") }
  let original = song.to_lrc()
  let audio : @audio.Envelope = {
    duration_ms: 4000,
    energy: Array::makei(400, i => {
      if i == 139 || i == 140 {
        0.06
      } else if (i >= 110 && i < 190) || (i >= 200 && i < 300) {
        0.4
      } else {
        0.0
      }
    }),
  }
  let draft = song.draft(audio)
  assert_eq(draft.estimated, 1)
  assert_eq(draft.kept, 1)
  assert_eq(draft.skipped, 1)
  assert_eq(song.to_lrc(), original)
  assert_eq(song.timed_count(), 1)
  assert_eq(draft.project.timed_count(), 2)
  let output = draft.project.to_lrc()
  assert_eq(
    output, "[00:01.000]<00:01.100>きょ<00:01.400>う。<00:01.900>\n[00:02.000]<00:02.100>光<00:02.900>\n[00:03.000]帰ろう\n",
  )
  assert_true(
    draft.project
    .to_ass()
    .contains("{\\k10}\u{200B}{\\kf30}きょ{\\kf50}う。"),
  )
  guard @moonkara.from_lrc(output) is Ok(copy) else { fail("reimport") }
  let again = copy.draft(audio)
  assert_eq(again.estimated, 0)
  assert_eq(again.kept, 2)
  assert_eq(again.skipped, 1)
  assert_eq(again.project.to_ass(), draft.project.to_ass())
}

///|
test "respect the next line start and clip the last voiced line to audio" {
  guard @moonkara.from_lrc("[00:00]月\n[00:00.550]星\n[00:02]花") is Ok(song) else {
    fail("import")
  }
  let audio : @audio.Envelope = {
    duration_ms: 987,
    energy: Array::make(99, 0.4),
  }
  let draft = song.draft(audio)
  assert_eq(draft.estimated, 2)
  assert_eq(draft.kept, 0)
  assert_eq(draft.skipped, 1)
  assert_eq(draft.project.cues[0].end_ms, 550)
  assert_eq(draft.project.cues[1].end_ms, 987)
  assert_eq(draft.project.cues[2].end_ms, 6000)
  assert_true(draft.project.cues[2].marks.is_empty())
}
