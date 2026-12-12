///|
test "burn accepts local paths but rejects URLs, streams and network shares" {
  for
    valid in [
      "./月 の道.wav", "/tmp/夜の街.mp4", "D:\\歌 [1], '雪'.ass",
    ] {
    assert_true(local_path(valid))
  }
  for
    invalid in [
      "", "https://example.org/歌.mp4", "file:/音.wav", "pipe:0", "concat:a|b",
      "a\u0000b", "//share/音.wav", "\\\\share\\夜.mp4", "D:\\歌.wav:other",
    ] {
    assert_false(local_path(invalid))
  }
}

///|
test "burn passes the media as a single argument with a constant ASS filter" {
  let video = "/動画/星 [1]; '月', 春.mp4"
  let args = burn_args(video, wav=false)
  assert_eq(args.count(video), 1)
  assert_true(args.contains("-n"))
  assert_false(args.contains("-y"))
  assert_true(args.contains("0:V:0"))
  assert_true(args.contains("0:a:0?"))
  assert_true(args.contains("pad=ceil(iw/2)*2:ceil(ih/2)*2,ass=caption.ass"))
  assert_false(args.contains("lavfi"))
  let sound = burn_args("/音/帰り道.wav", wav=true)
  assert_true(sound.contains("lavfi"))
  assert_true(sound.contains("1:v:0"))
  assert_true(sound.contains("0:a:0"))
  assert_true(sound.contains("-shortest"))
  assert_true(sound.contains("zerolatency"))
}

///|
async test "failed encoder leaves neither a partial output nor a staging directory" {
  let folder = @fs.tmpdir(prefix="moonkara-burn")
  defer @fs.remove(folder)
  let input = "\{folder}/元.wav"
  let subs = "\{folder}/歌.ass"
  @fs.write_binary(input, b"RIFF")
  defer @fs.remove(input)
  @fs.write_text(subs, "[Script Info]")
  defer @fs.remove(subs)
  let failed = try {
    encode_media(
      "moonkara-missing-encoder",
      input,
      Burn(subs),
      "\{folder}/結果.mp4",
    )
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(@fs.readdir(folder, include_hidden=true).length(), 2)
  assert_eq(@fs.read_binary(input), b"RIFF")
  assert_eq(@fs.read_text(subs), "[Script Info]")
}

///|
test "extract selects first audio stream without passing a user output path" {
  let file = "/音楽/星の帰り道 [1]; 春.mp4"
  let args = extract_args(file)
  assert_eq(args.count(file), 1)
  assert_true(args.contains("-n"))
  assert_true(args.contains("-protocol_whitelist"))
  assert_true(args.contains("file"))
  assert_true(args.contains("0:a:0"))
  assert_true(args.contains("44100"))
  assert_true(args.contains("pcm_s16le"))
  assert_eq(args.last(), Some("audio.wav"))
}

///|
async test "failed extraction leaves a pre-existing output unchanged" {
  let folder = @fs.tmpdir(prefix="moonkara-extract")
  defer @fs.remove(folder)
  let input = "\{folder}/歌.mp3"
  let output = "\{folder}/音.wav"
  @fs.write_binary(input, b"ID3")
  defer @fs.remove(input)
  @fs.write_binary(output, b"existing")
  defer @fs.remove(output)
  let failed = try {
    encode_media("moonkara-missing-encoder", input, Extract, output)
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(@fs.readdir(folder, include_hidden=true).length(), 2)
  assert_eq(@fs.read_binary(output), b"existing")
}
