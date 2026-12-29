///|
test "an internal kana separates the readings of the kanji on each side" {
  let cue : @timeline.Cue = {
    text: "見上げて走り出す",
    start_ms: 100,
    end_ms: 3100,
    marks: [
      { text: "見上げて", start_ms: 300, },
      { text: "走り出す", start_ms: 1100, },
    ],
  }
  let dict = {
    "見上げて": "みあげて",
    "走り出す": "はしりだす",
  }
  let s = @ass.defaults(guide=Ruby)
  let line = @ass.reading_line(cue, s, dict)
  assert_true(line.inline)
  assert_eq(line.runs.map(p => p.text).join(""), cue.text)
  let labels = line.runs.filter(p => !p.kana.is_empty())
  assert_eq(labels.map(p => (p.text, p.kana)), [
    ("見上", "みあ"),
    ("走", "はし"),
    ("出", "だ"),
  ])
  assert_eq(labels.map(p => (p.ink[0].start_ms, p.ink[0].end_ms)), [
    (300, 700),
    (1100, 1600),
    (2100, 2600),
  ])
  let focus = @ass.reading_line(
    cue,
    @ass.defaults(guide=Dual, effect=Focus),
    dict,
  )
  assert_eq(focus.runs[4].ink[0].start_ms, 1100)
  assert_eq(focus.runs[4].ink[0].end_ms, 3100)
}

///|
test "dense neighbouring readings have a gutter and borrow space only from open sides" {
  let cue : @timeline.Cue = {
    text: "あ光月い",
    start_ms: 0,
    end_ms: 2000,
    marks: [],
  }
  let line = @ass.reading_line(cue, @ass.defaults(guide=Ruby), {
    "光": "ひかり",
    "月": "つき",
  })
  let a = line.runs[1]
  let b = line.runs[2]
  assert_true(a.left >= 0 && b.left + 2 * b.scale <= line.width)
  assert_true(b.left - (a.left + 3 * a.scale) >= 275)
  assert_true(a.shift.abs() <= 80 && b.shift.abs() <= 80)
  assert_true(a.ink.is_empty() && b.ink.is_empty())
  let doc = @ass.render([cue], settings=@ass.defaults(guide=Ruby))
  assert_false(doc.contains("\\kt"))
}

///|
test "reading fragments inherit mark changes without advancing the lead-in clock" {
  let cue : @timeline.Cue = {
    text: "星空",
    start_ms: 1000,
    end_ms: 3000,
    marks: [{ text: "星", start_ms: 1500, }, { text: "空", start_ms: 2600, }],
  }
  let dict = { "星空": "ほしぞら" }
  let s = @ass.style("#FFFFFF", "#FF6600", 72, Ruby, gradient="#00FFEE").unwrap()
  let line = @ass.reading_line(cue, s, dict)
  assert_eq(line.runs[0].ink.map(p => (p.unit, p.text, p.start_ms, p.end_ms)), [
    (0, "ほし", 1500, 2600),
    (1, "ぞら", 2600, 3000),
  ])
  let result = @ass.render([cue], settings=s, dictionary=dict)
  assert_true(result.contains("\\kt50\\kf110}ほし"))
  assert_true(
    result.contains("\\1c&H00EEFF00&\\2c&H00FFFFFF&\\kt160\\kf40}ぞら"),
  )
  assert_true(
    result.contains("\\N{\\rKaraoke\\kt0}{\\k50}\u{200B}{\\kf110}星"),
  )
}

///|
test "ambiguous interior sounds stay in one reading, and a single kana can span two marks" {
  let cue : @timeline.Cue = {
    text: "見か月",
    start_ms: 0,
    end_ms: 3000,
    marks: [],
  }
  let s = @ass.defaults(guide=Ruby)
  let line = @ass.reading_line(cue, s, { "見か月": "みかかづき" })
  assert_eq(line.runs.length(), 1)
  let short : @timeline.Cue = {
    ..cue,
    text: "明日",
    marks: [{ text: "明", start_ms: 500, }, { text: "日", start_ms: 1300, }],
  }
  let other = @ass.reading_line(
    short,
    @ass.defaults(guide=Ruby, effect=Focus),
    { "明日": "ひ" },
  )
  assert_eq(other.runs[0].ink.map(p => (p.start_ms, p.end_ms)), [(500, 3000)])
}
