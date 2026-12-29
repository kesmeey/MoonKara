///|
test "live analysis and suppression accept bounded strengths and local WAVs only" {
  guard live_args(["live", "空.json", "歌.WAV", "out.json"]) is Some(r) else {
    fail("live")
  }
  assert_eq(r.strength, 0)
  assert_true(r.task is Analyze("空.json"))
  assert_true(
    live_args(["live", "歌.json", "歌.wav", "out.json", "--dereverb", "100"])
    is Some({ strength: 100, .. }),
  )
  assert_true(
    live_args(["dereverb", "歌.wav", "音声.WAV"])
    is Some({ task: Suppress, strength: 50, .. }),
  )
  assert_true(
    live_args(["dereverb", "歌.wav", "比較.wav", "0"])
    is Some({ strength: 0, .. }),
  )
  for
    invalid in [
      ["live", "歌.json", "歌.mp3", "out.json"],
      ["live", "歌.json", "歌.wav", "out.lrc"],
      ["live", "歌.json", "歌.wav", "out.json", "--dereverb", "-1"],
      ["live", "歌.json", "歌.wav", "out.json", "50"],
      ["live", "https://example.org/曲.json", "a.wav", "b.json"],
      ["live", "a.json", "//server/曲.wav", "b.json"],
      ["live", "a.json", "a.wav", "file:///b.json"],
      ["dereverb", "a.wav", "b.wav", "101"],
      ["dereverb", "a.wav", "b.wav", "10.5"],
      ["dereverb", "a.wav", "b.wav", ""],
      ["dereverb", "a.wav", "b.mp3"],
      ["dereverb", "a.wav", "b.wav", "6553600000"],
      ["dereverb", "a.wav", "b.wav", "--help"],
    ] {
    assert_true(live_args(invalid[:]) is None)
  }
  for l in [@ui.Zh, @ui.Ja, @ui.En] {
    assert_true(
      l.help().contains("live PROJECT.moonkara.json VOICE.wav REPORT.json"),
    )
    assert_true(l.help().contains("dereverb VOICE.wav NEW.wav"))
  }
}

///|
async test "live exports are local, read-only, multitrack-aware and never overwrite an input" {
  let dir = @fs.tmpdir(prefix="moonkara-live")
  defer @fs.remove(dir, recursive=true)
  let src = dir + "/音声.wav"
  let dst = dir + "/結果.wav"
  let project = dir + "/本番.moonkara.json"
  let report = dir + "/レポート.json"
  guard @audio.encode_wav(FixedArray::make(16000, 0.0F), 16000) is Ok(wav) else {
    fail("wav")
  }
  @fs.write_binary(src, wav)
  guard @moonkara.from_lrc("[00:00]夜空<00:00.50>") is Ok(song) else {
    fail("song")
  }
  let s : @workspace.Session = {
    song,
    name: "月夜",
    notes: @reading.empty_notes(),
    evidence: @workspace.no_evidence(),
    plain: "",
    readings: "",
    language: Ja,
    settings: @ass.defaults(),
    row: 0,
    unit: 0,
    ms: 0,
  }
  let mix : @workspace.Mix = {
    active: 1,
    tracks: [
      { role: "main", visible: true, session: s, },
      {
        role: "duet",
        visible: false,
        session: { ..s, notes: { pins: [], locked: [0], }, },
      },
    ],
  }
  let raw = mix.encode()
  @fs.write_text(project, raw)
  guard live_args(["live", project, src, report, "--dereverb", "40"]) is Some(a) else {
    fail("args")
  }
  assert_true(live_run(@ui.En, a) is Ok(_))
  let data = @fs.read_text(report)
  assert_true(data.contains("\"active\":1"))
  assert_true(data.contains("\"duration_ms\":1000"))
  assert_true(data.contains("\"sample_rate\":16000"))
  assert_true(data.contains("\"channels\":1"))
  assert_true(data.contains("\"dereverb\":40"))
  assert_true(data.contains("\"events\":[]"))
  assert_true(data.contains("\"tails\":[]"))
  assert_false(data.contains("月夜") || data.contains("夜空"))
  assert_true(live_run(@ui.En, a) is Err(msg) && msg.contains("already exists"))
  assert_eq(@fs.read_text(report), data)
  assert_eq(@fs.read_text(project), raw)
  guard live_args(["dereverb", src, dst, "0"]) is Some(b) else { fail("args") }
  assert_true(live_run(@ui.Ja, b) is Ok(_))
  assert_eq(@fs.read_binary(dst), wav)
  assert_true(live_run(@ui.En, { ..b, dest: src, }) is Err(_))
  assert_eq(@fs.read_binary(src), wav)
  let bad = dir + "/破損.wav"
  @fs.write_text(bad, "invalid")
  let unused = dir + "/新規.json"
  assert_true(
    live_run(@ui.Zh, { ..a, voice: bad, dest: unused, }) is Err(msg) &&
    msg.contains("WAV"),
  )
  @fs.write_text(dir + "/invalid.json", "{}")
  assert_true(
    live_run(@ui.En, {
      ..a,
      task: Analyze(dir + "/invalid.json"),
      dest: unused,
    })
    is Err(_),
  )
  assert_false(@fs.exists(unused))
  assert_eq(@fs.readdir(dir, include_hidden=true).length(), 6)
}
