///|
fn ruby_cues() -> Array[@timeline.Cue] {
  [
    {
      start_ms: 0,
      end_ms: 4000,
      text: "夜空に小さな星ひとつ",
      marks: [
        { start_ms: 250, text: "夜", },
        { start_ms: 500, text: "空", },
        { start_ms: 1000, text: "に小", },
        { start_ms: 1500, text: "さな", },
        { start_ms: 2000, text: "星ひとつ", },
      ],
    },
  ]
}

///|
test "one document retains all three styles, independent marks and aligned ruby" {
  guard @ass.style("#FFFFFF", "#FFDB5C", 96, Ruby, gradient="#00FFAB", anchor=8)
    is Some(a) else {
    fail("a")
  }
  guard @ass.style(
      "#FFF5F5",
      "#FA79EF",
      96,
      Ruby,
      placement=Below,
      gradient="#21E3EA",
      anchor=2,
      effect=Focus,
    )
    is Some(b) else {
    fail("b")
  }
  guard @ass.style("#FFDDD8", "#7AEA7A", 96, Ruby, anchor=5) is Some(c) else {
    fail("c")
  }
  let tracks : Array[@ass.Track] = [
    { cues: ruby_cues(), settings: a, dictionary: {}, },
    { cues: ruby_cues(), settings: b, dictionary: {}, },
    {
      cues: [
        {
          start_ms: 0,
          end_ms: 4000,
          text: "きょうは星の帰り道",
          marks: [],
        },
      ],
      settings: c,
      dictionary: {},
    },
  ]
  let doc = @ass.render_tracks(tracks)
  assert_eq(doc.split("[Events]").count(), 2)
  assert_eq(doc.split("Dialogue: ").count(), 4)
  assert_eq(doc.split("\nStyle: ").count(), 7)
  assert_true(doc.contains("Style: Karaoke,Noto Sans CJK JP,96,"))
  assert_true(doc.contains("Style: Karaoke2,Noto Sans CJK JP,96,"))
  assert_true(doc.contains("Style: Default3,Noto Sans CJK JP,96,"))
  assert_true(doc.contains("\\kt25\\kf25}よぞ{"))
  assert_true(doc.contains("\\kt50\\kf50}ら{"))
  assert_true(doc.contains("}ちい{"))
  assert_true(doc.contains("}ほし{"))
  assert_true(doc.contains("}かえ{") && doc.contains("}みち\\N"))
  assert_true(doc.contains("\\N{\\rKaraoke\\kt0}{\\k25}\u{200B}{\\kf25}夜"))
  assert_true(doc.contains("{\\1c&H0070E4BF&}{\\kf50}空"))
  assert_true(doc.contains("{\\rKaraoke2\\1c&H00F5F5FF&"))
  assert_true(doc.contains("星ひとつ\\N{\\fscy50"))
  assert_true(doc.contains("\\N{\\rDefault3}きょうは星の帰り道"))
  assert_eq(
    @ass.render_tracks([tracks[0]]),
    @ass.render(ruby_cues(), settings=a),
  )
  assert_eq(@ass.render_tracks([]), @ass.render([]))
}

///|
test "ruby preserves compounds, trailing kana, punctuation, unknown and surrogate pairs" {
  let line = "夜空に小さな星ひとつ♪おどるガ ｶﾞ😀龘"
  let parts = @ass.ruby(line, {})
  assert_eq(parts.map(p => p.text).join(""), line)
  assert_eq(parts.filter(p => !p.kana.is_empty()).map(p => (p.text, p.kana)), [
    ("夜空", "よぞら"),
    ("小", "ちい"),
    ("星", "ほし"),
  ])
  assert_true(parts.last() is Some({ text: "龘", kana: "", unknown: true, }))
  let dictionary = {
    "明日": "あす",
    "明日の空": "あすのそら",
    "𠮷": "よし",
  }
  assert_eq(
    @ass.ruby("明日の空と𠮷", dictionary).map(p => (p.text, p.kana)),
    [("明日の空", "あすのそら"), ("と", ""), ("𠮷", "よし")],
  )
}

///|
test "ruby timing is independent of dictionary boundaries and passes literal text safely" {
  let a = @ass.defaults(guide=Ruby, effect=Step, placement=Below)
  let doc = @ass.render(ruby_cues(), settings=a)
  assert_true(
    doc.contains(
      "{\\k25}\u{200B}{\\k25}夜{\\k50}空{\\k50}に小{\\k50}さな{\\k200}星ひとつ{\\k0}\\N",
    ),
  )
  let plain : Array[@timeline.Cue] = [
    {
      start_ms: 0,
      end_ms: 1200,
      text: "きょうは 　　 音♪{\\i1}",
      marks: [],
    },
  ]
  let literal = @ass.render(plain, settings=a)
  assert_true(literal.contains("｛＼i1｝"))
  assert_false(literal.contains("{\\i1}"))
  let untranslated = [{ ..plain[0], text: "きょうも🎵", }]
  assert_eq(@ass.render(untranslated, settings=a), @ass.render(untranslated))
}

///|
test "overlong ruby and very long lines fall back to a full line reading" {
  let s = @ass.defaults(guide=Ruby)
  let text = "星の帰り道、星の帰り道、星の帰り道、星の帰り道、星の帰り道"
  let cues : Array[@timeline.Cue] = [
    { start_ms: 0, end_ms: 5000, text, marks: [], },
    { start_ms: 5000, end_ms: 6000, text: "夜", marks: [], },
  ]
  let dictionary = { "夜": "よるのとき" }
  assert_eq(
    @ass.render(cues, settings=s, dictionary~),
    @ass.render(cues, settings=@ass.defaults(guide=Hiragana), dictionary~),
  )
}

///|
test "effect limits, RGB interpolation and short-event fades" {
  for
    (outline, shadow, fade, gradient) in [
      (-1, 0, 0, ""),
      (11, 0, 0, ""),
      (0, -1, 0, ""),
      (0, 9, 0, ""),
      (0, 0, -1, ""),
      (0, 0, 1001, ""),
      (0, 0, 0, "#ff00ff,"),
    ] {
    assert_true(
      @ass.style(
        "#222222",
        "#000000",
        72,
        Off,
        outline~,
        shadow~,
        fade~,
        gradient~,
      )
      is None,
    )
  }
  guard @ass.style(
      "#222222",
      "#000000",
      72,
      Off,
      outline=10,
      shadow=8,
      fade=1000,
      gradient="#ffffff",
    )
    is Some(s) else {
    fail("style")
  }
  assert_eq(@ass.accent_at(s, 0, 5), "#000000")
  assert_eq(@ass.accent_at(s, 2, 5), "#808080")
  assert_eq(@ass.accent_at(s, 4, 5), "#FFFFFF")
  assert_eq(@ass.accent_at(s, 0, 1), "#000000")
  assert_eq(@ass.accent_at(s, -1, 5), "#000000")
  assert_eq(@ass.accent_at(s, 6, 5), "#FFFFFF")
  let cues = ruby_cues()
  cues.push({ start_ms: 5000, end_ms: 5150, text: "空", marks: [], })
  let doc = @ass.render(cues, settings=s)
  assert_true(doc.contains(",1,10,8,2,80,80,72,1"))
  assert_true(doc.contains("{\\fad(1000,1000)}{\\k25}"))
  assert_true(doc.contains("{\\1c&H00808080&}{\\kf50}に小"))
  assert_true(doc.contains("{\\fad(75,75)}空"))
  assert_eq(@ass.accent_at(@ass.defaults(), 1, 2), "#FFDB5C")
}
