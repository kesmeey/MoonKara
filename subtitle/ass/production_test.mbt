///|
test "single karaoke cue gets dual readings, three stops, an outer border and four count-in dots" {
  let cues : Array[@timeline.Cue] = [
    {
      start_ms: 3000,
      end_ms: 5000,
      text: "明日も明日",
      marks: [
        { start_ms: 3000, text: "明日", },
        { start_ms: 3500, text: "も", },
        { start_ms: 4000, text: "明日", },
      ],
    },
    {
      start_ms: 5000,
      end_ms: 7000,
      text: "明日",
      marks: [{ start_ms: 5000, text: "明日", }],
    },
  ]
  guard @ass.style(
      "#FFFFFF",
      "#FFAA00",
      72,
      Dual,
      gradient="#FFFFBB",
      middle="#EFB720",
      countdown=true,
      alternate=true,
      rim=2,
      font="Yu Gothic",
    )
    is Some(settings) else {
    fail("style")
  }
  let tracks : Array[@ass.Track] = [
    { cues, settings, dictionary: { "明日": "あした" }, },
  ]
  let data = @ass.render_tracks(tracks, notes=[
    { pins: [{ row: 0, at: 3, word: "明日", kana: "あす", }], locked: [], },
  ])
  assert_true(data.contains("ashitamoasu"))
  assert_true(data.contains("\\bord6"))
  assert_true(data.contains("\\pos(960,1008)"))
  assert_true(data.contains("● ● ● ●"))
  assert_eq(data.split("Dialogue:").count(), 9)
  assert_eq(@ass.display_start(cues, 1, settings), 3000)
  assert_eq(@ass.accent_at(settings, 1, 3), "#EFB720")
  assert_true(data.contains("Yu Gothic,72"))
  assert_true(data.contains("{\\k200}"))
  assert_true(@ass.count_start(cues, 1) is None)
}

///|
test "font and outline inputs cannot introduce ASS or CSS commands" {
  for bad in ["", "  ", "font,72", "A;B", "@Yu Gothic", "X\nY", "a\\b", "ab\"c"] {
    assert_true(@ass.style("#ffffff", "#ffaa33", 72, Off, font=bad) is None)
  }
  assert_true(@ass.style("#ffffff", "#ffaa33", 72, Ruby, rim=9) is None)
  assert_true(@ass.style("#ffffff", "#ffaa33", 72, Ruby, middle="bad") is None)
}

///|
test "SRT and WebVTT keep original line boundaries, sorted across tracks, without styling" {
  let c : @timeline.Cue = {
    start_ms: 3600001,
    end_ms: 3600101,
    text: "<星>&",
    marks: [],
  }
  let first : @ass.Track = {
    cues: [c],
    settings: @ass.defaults(),
    dictionary: {},
  }
  let second = {
    ..first,
    cues: [{ ..c, start_ms: 11, end_ms: 500, text: "海", }],
  }
  let vtt = @ass.captions([first, second], web=true)
  assert_true(vtt.has_prefix("WEBVTT\n\n1\n00:00:00.011 --> 00:00:00.500\n海"))
  assert_true(vtt.contains("01:00:00.001 --> 01:00:00.101\n&lt;星&gt;&amp;"))
  assert_true(
    @ass.captions([first, second]).contains("01:00:00,001 --> 01:00:00,101"),
  )
}
