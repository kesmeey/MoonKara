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
  assert_true(
    content.contains("Karaoke,Noto Sans CJK JP,96,&H00BC3A12,&H004499FF,"),
  )
  assert_true(
    content.contains(
      "よぞら\\N{\\rKaraoke}{\\k5}\u{200B}{\\kf115}夜{\\kf80}空",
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
