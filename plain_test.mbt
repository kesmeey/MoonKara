///|
test "voiceless singing onset uses only free context and clips the preceding line" {
  guard @moonkara.plan_plain("あ\nかた", 325, {}) is Ok(plan) else {
    fail("plan")
  }
  let labels = Array::make(16, 29)
  labels[3] = 1
  labels[8] = 11 // k has four blank frames of lead-in.
  labels[9] = 1
  labels[11] = 20 // t has only one blank frame; keep the CTC center.
  labels[12] = 1
  assert_true(plan.push_window(Some(singing_peaks(labels))) is Ok(_))
  guard plan.finish() is Ok(song) else { fail("finish") }
  assert_eq(song.cues[0].marks[0].start_ms, 72)
  assert_eq(song.cues[0].end_ms, 132)
  assert_eq(song.cues[1].start_ms, 132)
  assert_eq(song.cues[1].marks.map(m => m.start_ms), [132, 232])
  assert_true(plan.weak_marks().is_empty())
}

///|
test "consonant correction never crosses a skipped window or affects Kaiwa" {
  guard @moonkara.plan_plain("か", 13005, {}) is Ok(plan) else { fail("plan") }
  assert_true(plan.push_window(None) is Ok(_))
  let right = Array::make(200, 29)
  right[51] = 11
  right[52] = 1
  assert_true(plan.push_window(Some(singing_peaks(right))) is Ok(_))
  guard plan.finish() is Ok(song) else { fail("finish") }
  assert_eq(song.cues[0].marks[0].start_ms, 10032)
  guard @moonkara.plan_plain("け", 165, {}, singing=false) is Ok(kana) else {
    fail("speech")
  }
  // Kaiwa label 19 is a whole kana, not Latin s.
  assert_true(kana.push_window(Some(peaks([0, 0, 0, 0, 0, 19, 0, 0]))) is Ok(_))
  guard kana.finish() is Ok(speech) else { fail("speech") }
  assert_eq(speech.cues[0].marks[0].start_ms, 112)
}

///|
test "a supported line still reports an individual weak unit, with no partial or duplicate evidence" {
  guard @moonkara.plan_plain("あ\nいう", 165, {}) is Ok(plan) else {
    fail("plan")
  }
  assert_true(plan.weak_marks().is_empty())
  let seq = singing_peaks([29, 1, 29, 9, 29, 2, 29, 29])
  assert_true(plan.push_window(Some(seq)) is Ok(_))
  assert_true(plan.finish() is Ok(_))
  let marks = plan.weak_marks()
  assert_eq(marks, [(1, 1)])
  marks.clear()
  assert_eq(plan.weak_marks(), [(1, 1)])
  assert_true(plan.finish() is Ok(_))
  assert_eq(plan.weak_marks(), [(1, 1)])
}

///|
test "line alignment can report weak targets without changing the compatibility API" {
  guard @moonkara.from_lrc("[0:00]あいう") is Ok(song) else {
    fail("import")
  }
  let seq = singing_peaks([29, 1, 29, 9, 29, 2, 29, 29])
  guard song.align_kana_report(0, 2640, seq, {}, singing=true)
    is Ok((result, weak)) else {
    fail("report")
  }
  guard song.align_kana(0, 2640, seq, {}, singing=true) is Ok(other) else {
    fail("compatibility")
  }
  assert_eq(result.to_lrc(), other.to_lrc())
  assert_eq(weak, [2])
}

///|
test "a global path crosses a seam once, disregarding predictions from overlap" {
  guard @moonkara.plan_plain("\u{FEFF}「あい」\r\n \nいあ。", 14205, {})
    is Ok(plan) else {
    fail("plan")
  }
  assert_true(plan.finish() is Err(InvalidFrames))
  guard plan.next_window() is Some(first) else { fail("window") }
  assert_eq(
    (first.start_ms, first.end_ms, first.skip, first.keep),
    (0, 11000, 0, 500),
  )
  assert_true(plan.push_window(Some(singing_peaks([1]))) is Err(InvalidFrames))
  let left = Array::make(549, 29)
  left[497] = 1
  left[507] = 9 // right context
  assert_true(plan.push_window(Some(singing_peaks(left))) is Ok(_))
  guard plan.next_window() is Some(second) else { fail("second") }
  assert_eq(
    (second.start_ms, second.end_ms, second.skip, second.keep),
    (9000, 14205, 50, 210),
  )
  let right = Array::make(260, 0)
  right[2] = 1 // left context
  right[51] = 9
  right[150] = 9
  right[152] = 1
  assert_true(plan.push_window(Some(singing_peaks(right))) is Ok(_))
  assert_true(plan.next_window() is None)
  assert_true(plan.push_window(None) is Err(InvalidFrames))
  guard plan.finish() is Ok(song) else { fail("path") }
  assert_eq(song.cues.map(c => c.text), ["「あい」", "いあ。"])
  assert_eq(song.cues[0].marks.map(m => m.start_ms), [9952, 10032])
  assert_eq(song.cues[1].marks.map(m => m.start_ms), [12012, 12052])
  assert_true(song.cues[0].end_ms <= song.cues[1].start_ms)
  guard @moonkara.from_lrc(song.to_lrc()) is Ok(copy) else {
    fail("round trip")
  }
  assert_eq(copy.to_ass(), song.to_ass())
}

///|
test "silence keeps its duration and cannot consume notes, including with the kana model" {
  guard @moonkara.plan_plain("あ", 13005, {}, singing=false) is Ok(plan) else {
    fail("plan")
  }
  assert_true(plan.push_window(None) is Ok(_))
  let right = Array::make(200, 0)
  right[195] = 4
  assert_true(plan.push_window(Some(peaks(right))) is Ok(_))
  guard plan.finish() is Ok(song) else { fail("silence") }
  assert_eq(song.cues[0].marks[0].start_ms, 12912)
  assert_eq(song.cues[0].end_ms, 13005)
}

///|
test "weak rows are retained without marks and strict callers can reject partial alignment" {
  guard @moonkara.plan_plain("あ\n\nい", 125, {}) is Ok(plan) else {
    fail("plan")
  }
  assert_true(
    plan.push_window(Some(singing_peaks([29, 1, 29, 29, 29, 29]))) is Ok(_),
  )
  guard plan.finish() is Ok(song) else { fail("keep first line") }
  assert_eq(song.timed_count(), 1)
  assert_eq(song.cues[1].text, "い")
  assert_true(song.cues[1].marks.is_empty())
  guard @moonkara.plan_plain("あ\n\nい", 125, {}, partial=false) is Ok(strict) else {
    fail("strict")
  }
  assert_true(
    strict.push_window(Some(singing_peaks([29, 1, 29, 29, 29, 29]))) is Ok(_),
  )
  assert_true(strict.finish() is Err(Insufficient(3)))
  guard @moonkara.plan_plain("あい", 125, {}) is Ok(silent) else {
    fail("plan")
  }
  assert_true(silent.push_window(None) is Ok(_))
  assert_true(silent.finish() is Err(Insufficient(0)))
}

///|
test "preflight rejects timestamps, unreadable lyrics, repeated labels without blanks and oversized jobs" {
  assert_true(@moonkara.looks_untimed("星の帰り道"))
  assert_false(@moonkara.looks_untimed("あ\n[00:01]い"))
  assert_false(@moonkara.looks_untimed("<00:01>空"))
  assert_true(@moonkara.plan_plain("\n　 ", 400, {}) is Err(NoLyrics))
  assert_true(
    @moonkara.plan_plain("あ\n[00:01]い", 400, {}) is Err(TimeTag(2)),
  )
  assert_true(
    @moonkara.plan_plain("あ\n\n龘", 400, {}, partial=false)
    is Err(Unreadable(3)),
  )
  assert_true(@moonkara.plan_plain("龘", 400, { "龘": "とう" }) is Ok(_))
  assert_true(@moonkara.plan_plain("あ\nあ", 45, {}) is Err(Insufficient(2)))
  assert_true(@moonkara.plan_plain("あ", 600001, {}) is Err(TooLarge))
  assert_true(
    @moonkara.plan_plain("あ".repeat(2300), 600000, {}) is Err(TooLarge),
  )
}

///|
test "untimed level draft preserves text, trims rests and rejects silence" {
  let energy = Array::makei(140, i => {
    if (i >= 10 && i < 35) || (i >= 90 && i < 130) {
      0.5
    } else {
      0.0
    }
  })
  let audio : @audio.Envelope = { energy, duration_ms: 1400, }
  guard @moonkara.draft_plain("夜\n\n星", audio) is Ok(song) else {
    fail("draft")
  }
  assert_eq(song.cues.map(c => (c.start_ms, c.end_ms, c.text)), [
    (100, 350, "夜"),
    (900, 1300, "星"),
  ])
  assert_true(@moonkara.draft_plain("[0:00]夜", audio) is Err(TimeTag(1)))
  assert_true(
    @moonkara.draft_plain("夜", { ..audio, energy: Array::make(140, 0.0), })
    is Err(Insufficient(0)),
  )
}
