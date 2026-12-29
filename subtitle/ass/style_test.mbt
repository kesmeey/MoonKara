///|
test "style limits prevent inserting subtitle fields, colors use BGR" {
  assert_true(@ass.style("#ffeedd", "#000000", 35, Off) is None)
  assert_true(@ass.style("#ffeedd", "#000000", 109, Off) is None)
  assert_true(@ass.style("#ffeedd", "#00000,", 72, Off) is None)
  assert_true(@ass.style("#ffeedd\nStyle:", "#000000", 72, Off) is None)
  guard @ass.style("#ff9944", "#123abc", 96, Hiragana) is Some(s) else {
    fail("style")
  }
  let cues : Array[@timeline.Cue] = [
    {
      start_ms: 0,
      end_ms: 2000,
      text: "夜空",
      marks: [{ start_ms: 50, text: "夜", }, { start_ms: 1200, text: "空", }],
    },
  ]
  let content = @ass.render(cues, settings=s)
  assert_true(content.contains("\\kt5\\kf115}よぞ"))
  assert_true(
    content.contains("Karaoke,Noto Sans CJK JP,96,&H00BC3A12,&H004499FF,"),
  )
  assert_true(
    content.contains(
      "\\kt120\\kf80}ら\\N{\\rKaraoke\\kt0}{\\k5}\u{200B}{\\kf115}夜{\\kf80}空",
    ),
  )
}

///|
test "guide modes and exact word overrides" {
  assert_eq(
    @ass.pronunciation("星の帰り道", Hiragana, {}),
    "ほしのかえりみち",
  )
  assert_eq(
    @ass.pronunciation("星の帰り道", Katakana, {}),
    "ホシノカエリミチ",
  )
  assert_eq(
    @ass.pronunciation("星の帰り道", Romaji, {}),
    "hoshinokaerimichi",
  )
  assert_eq(@ass.pronunciation("星の帰り道", Off, {}), "")
  assert_eq(
    @ass.pronunciation("明日へ", Hiragana, { "明日へ": "あすえ" }),
    "あすえ",
  )
  assert_eq(@ass.pronunciation("♪", Hiragana, {}), "")
}

///|
test "guide and unmarked text both escape literal override tags" {
  let cues : Array[@timeline.Cue] = [
    { start_ms: 1200, end_ms: 3100, text: "星{\\b1}", marks: [], },
  ]
  let doc = @ass.render(cues, settings=@ass.defaults(guide=Hiragana))
  assert_true(doc.contains("ほし｛＼b1｝\\N{\\rDefault}星｛＼b1｝"))
  assert_false(doc.contains("{\\b1}"))
}

///|
fn phrase_with_delay() -> Array[@timeline.Cue] {
  [
    {
      start_ms: 1004,
      end_ms: 4511,
      text: "星の帰り道",
      marks: [
        { start_ms: 1501, text: "星", },
        { start_ms: 2495, text: "の", },
        { start_ms: 3505, text: "帰り道", },
      ],
    },
  ]
}

///|
test "presets keep old defaults and separate timing from appearance" {
  let cues = phrase_with_delay()
  let default_doc = @ass.render(cues)
  assert_eq(default_doc, @ass.render(cues, settings=@ass.preset(Starlight)))
  assert_true(
    default_doc.contains(
      "{\\k50}\u{200B}{\\kf100}星{\\kf101}の{\\kf100}帰り道",
    ),
  )
  let step = @ass.render(cues, settings=@ass.preset(Sakura))
  assert_true(
    step.contains(
      "\\kt251\\k100}かえりみち\\N{\\rKaraoke\\kt0}{\\k50}\u{200B}{\\k100}星{\\k101}の{\\k100}帰り道",
    ),
  )
  assert_false(step.contains("\\kf"))
  for
    settings in [
      @ass.preset(Starlight),
      @ass.preset(Sakura),
      @ass.preset(Aurora),
    ] {
    assert_eq(settings.anchor, 2)
    assert_true(
      @ass.style(
        settings.base,
        settings.accent,
        settings.size,
        settings.guide,
        effect=settings.effect,
        placement=settings.placement,
      )
      is Some(_),
    )
    assert_true(
      @ass.render(cues, settings~).contains(
        "Dialogue: 0,0:00:01.00,0:00:04.51,Karaoke,",
      ),
    )
  }
}

///|
test "the same ASS keypad alignment applies to plain and timed lines without shifting cues" {
  let cues = phrase_with_delay()
  cues.push({ start_ms: 5000, end_ms: 6000, text: "夜空", marks: [], })
  let original = @ass.render(cues)
  for anchor in 1..<=9 {
    guard @ass.style("#FFFFFF", "#FFDB5C", 72, Off, anchor~) is Some(settings) else {
      fail("anchor \{anchor}")
    }
    assert_eq(settings.anchor, anchor)
    let output = @ass.render(cues, settings~)
    let ending = ",\{anchor},80,80,72,1"
    let mut count = 0
    for line in output.split("\n") {
      if line.has_prefix("Style: ") {
        count += 1
        assert_true(line.has_suffix(ending))
      }
    }
    assert_eq(count, 2)
    assert_eq(output.replace_all(old=ending, new=",2,80,80,72,1"), original)
  }
  for anchor in [-1, 0, 10, 2147483647] {
    assert_true(@ass.style("#FFFFFF", "#FFDB5C", 72, Off, anchor~) is None)
  }
}

///|
test "focus switches on relative millisecond boundaries and resets the guide" {
  let doc = @ass.render(phrase_with_delay(), settings=@ass.preset(Aurora))
  assert_true(
    doc.contains(
      "{\\rKaraoke\\1c&H00FFE9E2&\\t(499,500,\\1c&H00D0F270&)\\t(1499,1500,\\1c&H00FFE9E2&)}星",
    ),
  )
  assert_true(
    doc.contains(
      "\\t(1499,1500,\\1c&H00D0F270&)\\t(2509,2510,\\1c&H00FFE9E2&)}の",
    ),
  )
  assert_true(
    doc.has_suffix("帰り道\\N{\\rDefault\\fs34\\bord2}hoshinokaerimichi\n"),
  )
  assert_false(doc.contains("{\\k"))
}

///|
test "guide below stops sweep, stays literal, and does not create timing" {
  let settings = @ass.defaults(guide=Katakana, placement=Below)
  let timed = @ass.render(phrase_with_delay(), settings~)
  assert_true(
    timed.contains("{\\kf100}帰り道{\\k0}\\N{\\rDefault\\fs36\\bord2}") &&
    timed.contains("\\kt50\\kf100}ホシ") &&
    timed.has_suffix("\\kt251\\kf100}カエリミチ\n"),
  )
  let plain : Array[@timeline.Cue] = [
    { start_ms: 0, end_ms: 3000, text: "星{\\k10}", marks: [], },
  ]
  let doc = @ass.render(plain, settings~)
  assert_true(
    doc.has_suffix(
      "星｛＼k10｝\\N{\\rDefault\\fs36\\bord2}ホシ｛＼k10｝\n",
    ),
  )
  assert_false(doc.contains("{\\k"))
  assert_eq(
    @ass.render(plain),
    @ass.render(plain, settings=@ass.defaults(placement=Below, effect=Focus)),
  )
}

///|
test "focus never treats a zero length rounded syllable as a full line" {
  let cues : Array[@timeline.Cue] = [
    {
      start_ms: 0,
      end_ms: 500,
      text: "夜空",
      marks: [{ start_ms: 0, text: "夜", }, { start_ms: 4, text: "空", }],
    },
  ]
  let doc = @ass.render(cues, settings=@ass.defaults(effect=Focus))
  assert_true(
    doc.has_suffix(
      "{\\rKaraoke\\1c&H00FFFFFF&}夜{\\rKaraoke\\t(499,500,\\1c&H00FFFFFF&)}空\n",
    ),
  )
  assert_false(doc.contains("\\t(0,0"))
}
