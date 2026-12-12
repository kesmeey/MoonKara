///|
test "line timings round across minute and hour boundaries" {
  let cues : Array[@timeline.Cue] = [
    { start_ms: 1234, end_ms: 59995, text: "君と,歩く", marks: [], },
    { start_ms: 59995, end_ms: 3599999, text: "春の空 🎵", marks: [], },
  ]
  assert_true(
    @ass.render(cues).has_suffix(
      "Dialogue: 0,0:00:01.23,0:01:00.00,Default,,0,0,0,,君と,歩く\nDialogue: 0,0:01:00.00,1:00:00.00,Default,,0,0,0,,春の空 🎵\n",
    ),
  )
}

///|
test "lyrics cannot inject ASS overrides, escapes or additional events" {
  let cues : Array[@timeline.Cue] = [
    {
      start_ms: 0,
      end_ms: 1,
      text: "{\\b1}歌\\N\r\nDialogue: 0,\r花\n星\u0000空",
      marks: [],
    },
  ]
  assert_true(
    @ass.render(cues).has_suffix(
      "Dialogue: 0,0:00:00.00,0:00:00.01,Default,,0,0,0,,｛＼b1｝歌＼N\\NDialogue: 0,\\N花\\N星\uFFFD空\n",
    ),
  )
}

///|
test "an empty timeline still has a style and event format" {
  let doc = @ass.render([])
  assert_true(doc.has_prefix("[Script Info]\nScriptType: v4.00+\n"))
  assert_true(doc.contains("[V4+ Styles]\nFormat: Name, Fontname,"))
  assert_true(doc.contains("\nStyle: Default,"))
  assert_true(doc.contains("[Events]\nFormat: Layer, Start, End,"))
  assert_false(doc.contains("Dialogue:"))
}
