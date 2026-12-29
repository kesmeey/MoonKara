///|
fn example_session() -> @workspace.Session raise {
  let lyrics = "[00:01.000]<00:01.100>夜空<00:01.700>に<00:02.500>\n[00:03]星"
  guard @moonkara.from_lrc(lyrics) is Ok(song) else { fail("import") }
  guard @ass.style(
      "#123456",
      "#AABBCC",
      64,
      @ass.Romaji,
      effect=@ass.Focus,
      placement=@ass.Below,
      anchor=7,
    )
    is Some(settings) else {
    fail("style")
  }
  {
    song,
    notes: { pins: [], locked: [], },
    evidence: @workspace.no_evidence(),
    name: "夏の夜空.lrc",
    plain: "あしたの空\n星の帰り道",
    readings: "明日\tあす\n",
    language: @ui.Ja,
    settings,
    row: 0,
    unit: 1,
    ms: 1786,
  }
}

///|
test "portable session preserves timing, text, custom readings and every style option" {
  let s = example_session()
  let raw = s.encode()
  guard @workspace.decode("\u{FEFF}" + raw) is Ok((restored, dict)) else {
    fail("cannot open saved document")
  }
  assert_eq(restored.encode(), raw)
  assert_eq(restored.name, s.name)
  assert_eq(restored.song.to_lrc(), s.song.to_lrc())
  assert_eq(restored.plain, s.plain)
  assert_eq(restored.readings, s.readings)
  assert_eq(dict.get("明日"), Some("あす"))
  assert_eq(@workspace.language_code(restored.language), "ja")
  assert_eq(restored.settings.base, "#123456")
  assert_eq(restored.settings.accent, "#AABBCC")
  assert_eq(restored.settings.size, 64)
  assert_true(restored.settings.guide is Romaji)
  assert_true(restored.settings.effect is Focus)
  assert_true(restored.settings.placement is Below)
  assert_eq(restored.settings.anchor, 7)
  assert_eq((restored.row, restored.unit, restored.ms), (0, 1, 1786))
}

///|
test "a line without marks, default settings and an empty custom dictionary can round trip" {
  let s = example_session()
  let plain = {
    ..s,
    readings: "",
    plain: "",
    settings: @ass.defaults(),
    row: 1,
    unit: 0,
    language: @ui.En,
  }
  guard @workspace.decode(plain.encode()) is Ok((restored, words)) else {
    fail("plain line")
  }
  assert_eq(restored.encode(), plain.encode())
  assert_true(words.is_empty())
  assert_eq(restored.settings.anchor, 2)
  assert_true(
    restored.settings.guide is Off &&
    restored.settings.effect is Sweep &&
    restored.settings.placement is Above,
  )
  assert_eq(@workspace.language_code(restored.language), "en")
}

///|
test "legacy version 1 projects without a position open at bottom center" {
  let raw = example_session().encode()
  let old = raw.replace_all(old=",\"anchor\":7", new="")
  assert_false(old.contains("\"anchor\""))
  guard @workspace.decode(old) is Ok((restored, _)) else {
    fail("legacy project")
  }
  assert_eq(restored.settings.anchor, 2)
  assert_eq(
    restored.encode(),
    raw.replace_all(old="\"anchor\":7", new="\"anchor\":2"),
  )
}

///|
test "do not partially restore damaged, unrecognized or malicious-looking JSON" {
  let s = example_session()
  let raw = s.encode()
  for
    source in [
      "",
      "{}",
      "[",
      raw + "extra",
      "{\u{22}version\u{22}:1," + raw[1:].to_owned(),
    ] {
    assert_true(@workspace.decode(source) is Err("format"))
  }
  for
    (old, new, reason) in [
      ("MoonKara", "Other", "format"),
      ("\"version\":1", "\"version\":999", "format"),
      ("\"ja\"", "\"xx\"", "format"),
      ("\"size\":64", "\"size\":64.3", "format"),
      ("\"ms\":1786", "\"ms\":2147483648", "format"),
      ("#AABBCC", "#12;bad", "style"),
      ("\"size\":64", "\"size\":9", "style"),
      ("\"anchor\":7", "\"anchor\":0", "style"),
      ("\"anchor\":7", "\"anchor\":10", "style"),
      ("\"anchor\":7", "\"anchor\":\"7\"", "format"),
      ("\"anchor\":7", "\"anchor\":2.7", "format"),
      ("\"anchor\":7", "\"anchor\":null", "format"),
      ("\"anchor\":7", "\"anchor\":false", "format"),
      ("\"anchor\":7", "\"anchor\":7,\"anchor\":2", "format"),
      ("\"focus\"", "\"spin\"", "style"),
      ("\"below\"", "\"other\"", "style"),
      ("\"romaji\"", "\"missing\"", "style"),
      ("あす", "ABC", "readings"),
      ("[00:01.000]", "[00:04.000]", "lyrics"),
      ("[00:03.000]", "[00:03.000][00:05.000]", "lyrics"),
    ] {
    let edited = raw.replace_all(old~, new~)
    assert_true(edited != raw)
    guard @workspace.decode(edited) is Err(code) else { fail(old) }
    assert_eq(code, reason)
  }
}

///|
test "validate cursor indices before the editor attempts to select anything" {
  let s = example_session()
  for
    invalid in [
      { ..s, ms: -1, },
      { ..s, unit: -1, },
      { ..s, unit: 2, },
      { ..s, row: 1, unit: 1, },
      { ..s, row: -1, },
      { ..s, row: 2, },
    ] {
    assert_true(@workspace.decode(invalid.encode()) is Err("position"))
  }
}

///|
test "a legacy project opens as one visible main track and keeps default effects" {
  let source =
    #|{"format":"MoonKara","version":1,"name":"春","lyrics":"[00:00.000]春\n","plain":"","readings":"","language":"ja","style":{"base":"#123456","accent":"#AABBCC","size":64,"guide":"off","effect":"step","placement":"above"},"row":0,"unit":0,"ms":350}
  guard @workspace.decode_mix(source) is Ok(mix) else { fail("legacy") }
  assert_eq(mix.active, 0)
  assert_eq(mix.tracks.length(), 1)
  let track = mix.tracks[0]
  assert_true(track.visible)
  assert_eq(track.role, "main")
  let style = track.session.settings
  assert_eq(
    (style.anchor, style.outline, style.shadow, style.fade, style.gradient),
    (2, 4, 1, 0, ""),
  )
  assert_eq(mix.encode(), track.session.encode())
  assert_true(mix.encode().contains("\"version\":1"))
}

///|
test "ruby and visual effects persist with strict types and ranges" {
  guard @ass.style(
      "#112233",
      "#FFEEDD",
      58,
      Ruby,
      outline=10,
      shadow=8,
      fade=1000,
      gradient="#ff3300",
    )
    is Some(settings) else {
    fail("ruby style")
  }
  let s = { ..example_session(), settings, }
  let raw = s.encode()
  guard @workspace.decode(raw) is Ok((restored, _)) else { fail("load") }
  assert_eq(restored.encode(), raw)
  let style = restored.settings
  assert_true(style.guide is Ruby)
  assert_eq(
    (style.outline, style.shadow, style.fade, style.gradient),
    (10, 8, 1000, "#FF3300"),
  )
  for
    (old, new, reason) in [
      ("\"outline\":10", "\"outline\":11", "style"),
      ("\"outline\":10", "\"outline\":null", "format"),
      ("\"shadow\":8", "\"shadow\":-1", "style"),
      ("\"shadow\":8", "\"shadow\":false", "format"),
      ("\"fade\":1000", "\"fade\":1001", "style"),
      ("\"fade\":1000", "\"fade\":\"300\"", "format"),
      ("#FF3300", "invalid", "style"),
      ("\"#FF3300\"", "null", "format"),
    ] {
    let edited = raw.replace_all(old~, new~)
    assert_true(@workspace.decode_mix(edited) is Err(code) && code == reason)
  }
}

///|
test "independent track contents and selected hidden track survive project roundtrip" {
  let first = example_session()
  guard @moonkara.from_lrc("[00:03]明日へ") is Ok(song) else {
    fail("second lyrics")
  }
  let second = {
    ..first,
    name: "ハモリ",
    song,
    unit: 0,
    plain: "明日へ",
    readings: "明日\tあした",
    settings: @ass.defaults(guide=Ruby),
  }
  let mix : @workspace.Mix = {
    tracks: [
      { session: first, visible: true, role: "main", },
      { session: second, visible: false, role: "harmony", },
      { session: first, visible: false, role: "translation", },
      { session: second, visible: true, role: "duet", },
    ],
    active: 1,
  }
  let raw = mix.encode()
  assert_true(raw.contains("\"version\":2"))
  guard @workspace.decode_mix("\u{FEFF}" + raw) is Ok(copy) else { fail("mix") }
  assert_eq(copy.encode(), raw)
  assert_eq(copy.active, 1)
  assert_eq(copy.tracks[1].role, "harmony")
  assert_false(copy.tracks[1].visible)
  assert_eq(copy.tracks[0].session.encode(), first.encode())
  assert_eq(copy.tracks[1].session.encode(), second.encode())
  guard @workspace.decode(raw) is Ok((selected, words)) else {
    fail("selected")
  }
  assert_eq(selected.encode(), second.encode())
  assert_eq(words.get("明日"), Some("あした"))
  let solo : @workspace.Mix = { tracks: [mix.tracks[3]], active: 0, }
  assert_true(
    @workspace.decode_mix(solo.encode()) is Ok(saved) &&
    saved.tracks[0].role == "duet",
  )
}

///|
test "reject damaged mixes atomically including hidden tracks and selection metadata" {
  let session = example_session()
  let a : @workspace.Track = { session, visible: true, role: "main", }
  let b : @workspace.Track = { session, visible: false, role: "duet", }
  let valid : @workspace.Mix = { tracks: [a, b], active: 0, }
  let malformed : Array[(@workspace.Mix, String)] = [
    ({ tracks: [], active: 0, }, "tracks"),
    ({ tracks: [a, b, b, b, b], active: 0, }, "tracks"),
    ({ tracks: [b, b], active: 0, }, "tracks"),
    ({ ..valid, active: 2, }, "position"),
    ({ ..valid, active: -1, }, "position"),
    ({ tracks: [a, { ..b, role: "other", }], active: 0, }, "tracks"),
    (
      { tracks: [a, { ..b, session: { ..session, unit: 9, }, }], active: 0, },
      "position",
    ),
    (
      {
        tracks: [a, { ..b, session: { ..session, readings: "星", }, }],
        active: 0,
      },
      "readings",
    ),
  ]
  for (mix, reason) in malformed {
    let raw = mix.encode()
    assert_true(@workspace.decode_mix(raw) is Err(code) && code == reason)
    assert_true(@workspace.decode(raw) is Err(code) && code == reason)
  }
  let raw = valid.encode()
  for
    (old, new) in [
      ("\"version\":2", "\"version\":1"),
      ("\"version\":1", "\"version\":2"),
      ("\"visible\":false", "\"visible\":null"),
      ("\"active\":0", "\"active\":true"),
      ("\"active\":0", "\"active\":1,\"active\":0"),
      ("\"role\":\"duet\"", "\"role\":\"duet\",\"role\":\"main\""),
      ("\"session\":{", "\"session\":{\"tracks\":[],"),
    ] {
    let edited = raw.replace_all(old~, new~)
    assert_true(@workspace.decode_mix(edited) is Err(_))
  }
}

///|
test "local readings and time locks validate against the current text and marks" {
  let s = example_session()
  let pinned = {
    ..s,
    notes: {
      pins: [{ row: 0, at: 0, word: "夜空", kana: "よぞら", }],
      locked: [0],
    },
  }
  let raw = pinned.encode()
  guard @workspace.decode(raw) is Ok((out, _)) else { fail("round trip") }
  assert_true(out.notes == pinned.notes)
  assert_true(
    @workspace.decode(raw.replace_all(old="\"at\":0", new="\"at\":1"))
    is Err("pin"),
  )
  assert_true(
    @workspace.decode(
      raw.replace_all(old="\"locked\":[0]", new="\"locked\":[1]"),
    )
    is Err("lock"),
  )
  assert_true(
    @workspace.decode(
      raw.replace_all(old="\"locked\":[0]", new="\"locked\":[0,0]"),
    )
    is Err("lock"),
  )
}

///|
test "review flags survive project roundtrips with empty boundaries and validate indices" {
  let s = example_session()
  guard @moonkara.from_lrc(
      "[0001.00]夜<0002.00>空<0003.00>\n[0003.50]\n[0006.50]海<0007.00>",
    )
    is Ok(song) else {
    fail("import")
  }
  let saved = { ..s, song, evidence: { weak: [(0, 1)], estimated: [1], }, }
  let bytes = saved.encode()
  guard @workspace.decode(bytes) is Ok((restored, _)) else { fail("decode") }
  assert_true(restored.evidence == saved.evidence)
  assert_eq(restored.song.window_end(0), Some(3500))
  assert_eq(restored.encode(), bytes)
  for
    invalid in [
      { ..saved, evidence: { weak: [(0, 2)], estimated: [], }, },
      { ..saved, evidence: { weak: [(0, 0), (0, 0)], estimated: [], }, },
      { ..saved, evidence: { weak: [], estimated: [8], }, },
      { ..saved, evidence: { weak: [(-1, 0)], estimated: [], }, },
    ] {
    assert_true(@workspace.decode(invalid.encode()) is Err("evidence"))
  }
}
