///|
fn review_song(lrc : String) -> @moonkara.Project raise {
  guard @moonkara.from_lrc(lrc) is Ok(project) else {
    fail("invalid review fixture")
  }
  project
}

///|
test "check structural findings in source order, preserve parallel rows and original times" {
  let project = review_song(
    "[00:00]星<00:02>\n[00:00]光<00:01>\n[00:01]あ<00:01.039>い<00:01.079>\n[00:01.500]月\n[00:02]空",
  )
  let original = project.to_lrc()
  let findings = project.review(None)
  assert_eq(findings.map(i => (i.row, i.unit, i.code)), [
    (2, 0, "overlap"),
    (2, 0, "short"),
    (3, 0, "overlap"),
    (3, 0, "untimed"),
    (4, 0, "untimed"),
  ])
  assert_eq(findings[0].duration_ms, 79)
  assert_eq((findings[1].at_ms, findings[1].duration_ms), (1000, 39))
  assert_eq(findings[2].duration_ms, 500)
  assert_eq(project.to_lrc(), original)
}

///|
test "early display is not a sung overlap, and exact 40 ms units are accepted" {
  let project = review_song(
    "[00:00]星<00:01>\n[00:00.800]<00:01>ひ<00:01.040>か<00:01.080>",
  )
  assert_true(project.review(None).is_empty())
  let near_limit = review_song("[35791:23.600]空<35791:23.647>")
  assert_true(near_limit.review(None).is_empty())
}

///|
test "report the first unit crossing the recording end once per row" {
  let project = review_song(
    "[00:00]星<00:00.250>の<00:00.500>空<00:00.800>\n[00:01]月<00:02>\n[00:02]夜",
  )
  let audio : @audio.Envelope = {
    duration_ms: 375,
    energy: Array::make(38, 0.5),
  }
  let findings = project.review(Some(audio))
  assert_eq(findings.map(i => (i.code, i.row, i.unit, i.at_ms)), [
    ("outside", 0, 1, 250),
    ("outside", 1, 0, 1000),
    ("outside", 2, 0, 2000),
  ])
  assert_eq(findings[0].duration_ms, 425)
  assert_eq(findings[1].duration_ms, 1000)
  // The default four-second hold of an untimed line is not a vocal release.
  let plain = review_song("[00:00]夜")
  assert_eq(plain.review(Some(audio)).map(i => i.code), ["untimed"])
}

///|
test "an isolated click in a quiet unit cannot prevent a silence finding" {
  let project = review_song("[00:00]あ<00:00.300>い<00:00.650>う<00:01>")
  let energy = Array::make(100, 0.25)
  for i in 30..<65 {
    energy[i] = 0.0005
  }
  energy[47] = 1.0
  let findings = project.review(Some({ duration_ms: 1000, energy, }))
  assert_eq(findings.map(i => (i.code, i.unit, i.at_ms, i.duration_ms)), [
    ("silent", 1, 300, 350),
  ])
}

///|
test "detect late sound and a silent ending while suppressing short pauses and internal rests" {
  let project = review_song("[00:00]き<00:01>み<00:02>")
  let energy = Array::make(200, 0.0)
  for i in 22..<45 {
    energy[i] = 0.2
  }
  for i in 105..<150 {
    energy[i] = 0.1
  }
  let findings = project.review(Some({ duration_ms: 2000, energy, }))
  assert_eq(findings.map(i => (i.code, i.unit, i.duration_ms)), [
    ("late_start", 0, 220),
    ("silent_tail", 1, 500),
  ])
  energy[21] = 0.2
  energy[150] = 0.1
  assert_true(project.review(Some({ duration_ms: 2000, energy, })).is_empty())
}

///|
test "quiet sustained tones survive a distant loud chorus and a nearby spike" {
  let project = review_song("[00:00]あ<00:03.000>っ<00:03.120>と<00:05>")
  let energy = Array::make(500, 0.0004)
  energy[34] = 1.0
  for i in 300..<312 {
    energy[i] = 0.0
  }
  for i in 390..<500 {
    energy[i] = 0.5
  }
  assert_true(project.review(Some({ duration_ms: 5000, energy, })).is_empty())
}

///|
test "ignore malformed envelopes without hiding timing errors" {
  let project = review_song("[00:00]き<00:00.010>み<00:01>")
  for energy in [[], Array::make(100, -1.0), Array::make(100, 1.1)] {
    let findings = project.review(Some({ duration_ms: 1000, energy, }))
    assert_eq(findings.map(i => i.code), ["short"])
  }
}

///|
test "activity pairs straddling the local gate update and partial bins at a boundary" {
  let project = review_song("[00:00]あ<00:00.201>い<00:00.381>う<00:00.560>")
  let energy = Array::make(56, 0.0)
  // The only voiced pair is split by the 100 ms gate update. Treat
  // partial bins at 201 ms and 381 ms as ambiguous, not evidence.
  energy[9] = 0.2
  energy[10] = 0.2
  energy[20] = 0.2
  energy[21] = 0.2
  energy[37] = 0.2
  energy[38] = 0.2
  let findings = project.review(Some({ duration_ms: 560, energy, }))
  assert_eq(findings.map(i => (i.code, i.unit, i.duration_ms)), [
    ("silent", 1, 180),
  ])
}
