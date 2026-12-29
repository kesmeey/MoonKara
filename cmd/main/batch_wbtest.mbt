///|
test "batch arguments accept one shared style and one or more local inputs" {
  guard batch_args(["出力", "野原.lrc", "夜"]) is Some(request) else {
    fail("default")
  }
  assert_true(request.style is Builtin(Starlight))
  assert_eq(request.output, "出力")
  assert_eq(request.inputs, ["野原.lrc", "夜"])
  assert_true(
    batch_args(["--preset", "sakura", "out", "歌.lrc"])
    is Some({ style: Builtin(Sakura), .. }),
  )
  assert_true(
    batch_args(["--preset", "aurora", "out", "歌.lrc"])
    is Some({ style: Builtin(Aurora), .. }),
  )
  assert_true(
    batch_args(["--style", "曲.moonkara.json", "out", "歌.lrc"])
    is Some({ style: Saved("曲.moonkara.json"), .. }),
  )
  for
    invalid in [
      [],
      ["out"],
      ["--preset", "unknown", "out", "歌.lrc"],
      ["--style", "曲.json", "--preset", "aurora", "out", "歌.lrc"],
      ["--style", "https://example.org/曲", "out", "歌.lrc"],
      ["out", "歌.lrc", "--preset", "sakura"],
    ] {
    assert_true(batch_args(invalid[:]) is None)
  }
  for lang in [@ui.Zh, @ui.Ja, @ui.En] {
    assert_true(
      lang
      .help()
      .contains("batch [--preset NAME | --style PROJECT.moonkara.json]"),
    )
  }
}

///|
async test "flat directory skips nested folders, reports bad lyrics and protects existing outputs" {
  let dir = @fs.tmpdir(prefix="moonkara-batch")
  defer @fs.remove(dir, recursive=true)
  let input = "\{dir}/春 の歌"
  let output = "\{dir}/出力"
  @fs.mkdir("\{input}/次", recursive=true)
  @fs.mkdir(output)
  @fs.write_text("\{input}/空.kara.LRC", "[00:01]あ<00:01.5>い<00:02>")
  @fs.write_text("\{input}/夜.lrc", "[00:01]夜")
  @fs.write_text("\{input}/星.lrc", "[00:00]星\n[00:01]月<00:00>光")
  @fs.write_text("\{input}/次/朝.lrc", "[00:00]朝")
  @fs.write_text("\{input}/歌.txt", "歌")
  @fs.write_text("\{output}/夜.ass", "original")
  let details : Map[String, Result[String, String]] = Map([])
  let response = batch_run(
    @ui.Ja,
    { style: Builtin(Starlight), output, inputs: [input], },
    fn(path, status) {
      details[@path.Path(path).basename().to_owned()] = status
    },
  )
  assert_true(response is Ok((1, 2)))
  assert_eq(details.length(), 3)
  assert_true(details["星.lrc"] is Err(msg) && msg.contains("2 行目"))
  assert_true(details["夜.lrc"] is Err(msg) && msg.contains("既に存在"))
  assert_true(details["空.kara.LRC"] is Ok(_))
  assert_eq(@fs.read_text("\{output}/夜.ass"), "original")
  assert_eq(
    @fs.read_text("\{input}/空.kara.LRC"),
    "[00:01]あ<00:01.5>い<00:02>",
  )
  assert_true(
    @fs.read_text("\{output}/空.kara.ass").contains("{\\kf50}あ{\\kf50}い"),
  )
  assert_eq(@fs.readdir(output, include_hidden=true).length(), 2)
}

///|
async test "colliding sources are all skipped even across folders and different case" {
  let dir = @fs.tmpdir(prefix="moonkara-batch")
  defer @fs.remove(dir, recursive=true)
  let other = "\{dir}/別"
  @fs.mkdir(other)
  let output = "\{dir}/新規\{@path.sep}出力"
  let first = "\{dir}/Live.lrc"
  let second = "\{other}/LIVE.LRC"
  let third = "\{dir}/朝.lrc"
  @fs.write_text(first, "[00:00]夏")
  @fs.write_text(second, "[00:00]冬")
  @fs.write_text(third, "[00:00]朝")
  let reports = []
  let result = batch_run(
    @ui.En,
    { style: Builtin(Starlight), output, inputs: [first, second, third], },
    fn(_, status) { reports.push(status) },
  )
  assert_true(result is Ok((1, 2)))
  assert_true(reports[0] is Err(msg) && msg.contains("Multiple inputs"))
  assert_true(reports[1] is Err(msg) && msg.contains("Multiple inputs"))
  assert_true(reports[2] is Ok(_))
  assert_eq(@fs.readdir(output, include_hidden=true), ["朝.ass"])
}

///|
async test "a valid shared project changes styling and readings without replacing input lyrics" {
  let dir = @fs.tmpdir(prefix="moonkara-batch")
  defer @fs.remove(dir, recursive=true)
  let file = "\{dir}/書式.moonkara.json"
  guard @moonkara.from_lrc("[00:11]夜空") is Ok(song) else { fail("song") }
  guard @ass.style("#FFFFFF", "#112233", 64, Hiragana, anchor=7)
    is Some(settings) else {
    fail("style")
  }
  let session : @workspace.Session = {
    song,
    notes: { pins: [], locked: [], },
    evidence: @workspace.no_evidence(),
    settings,
    name: "夜空",
    readings: "明日\tあす",
    plain: "",
    language: Ja,
    row: 0,
    unit: 0,
    ms: 11000,
  }
  @fs.write_text(file, session.encode())
  guard batch_style(@ui.En, Saved(file)) is Ok((style, words)) else {
    fail("project")
  }
  let input = "\{dir}/朝.lrc"
  let dest = "\{dir}/朝.ass"
  @fs.write_text(input, "[00:01]明日")
  let stage = staging_directory(dir)
  assert_true(batch_write(@ui.En, input, dest, stage, style, words) is Ok(_))
  let result = @fs.read_text(dest)
  guard @moonkara.from_lrc("[00:01]明日") is Ok(expected) else {
    fail("input")
  }
  assert_eq(
    result,
    @ass.render(expected.cues, settings~, dictionary={ "明日": "あす" }),
  )
  assert_true(result.contains("あす") && !result.contains("夜空"))
  assert_eq(@fs.readdir(stage, include_hidden=true).length(), 0)
}

///|
async test "empty input directories and invalid styles create no files" {
  let dir = @fs.tmpdir(prefix="moonkara-batch")
  defer @fs.remove(dir, recursive=true)
  let style = "\{dir}/書式.moonkara.json"
  @fs.write_text(style, "{}")
  let requests = []
  let request : BatchRequest = {
    style: Builtin(Starlight),
    output: "\{dir}/out",
    inputs: [dir],
  }
  let result = batch_run(@ui.Zh, request, fn(_, status) {
    requests.push(status)
  })
  assert_true(result is Ok((0, 1)))
  assert_true(requests[0] is Err(msg) && msg.contains("目录中没有"))
  @fs.write_text("\{dir}/歌.lrc", "[00:01]月")
  let failed = batch_run(@ui.Zh, { ..request, style: Saved(style), }, fn(
    _,
    status,
  ) {
    requests.push(status)
  })
  assert_true(failed is Err(msg) && msg.contains("项目文件"))
  assert_eq(requests.length(), 1)
  assert_false(@fs.exists(request.output))
}
