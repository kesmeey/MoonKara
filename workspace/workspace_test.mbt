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
