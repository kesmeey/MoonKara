///|
test "delivery refuses ambiguous or incomplete option combinations" {
  assert_true(options(["--alpha"], false) is None)
  assert_true(options(["--harmony", "a.wav"], true) is None)
  assert_true(
    options(["--backing", "b.wav", "--backing", "c.wav"], true) is None,
  )
  assert_true(
    options(
      [
        "--alpha", "--clean", "--fonts", "E:/字体", "--harmony", "c.wav", "--backing",
        "b.wav",
      ],
      true,
    )
    is Some(_),
  )
}

///|
test "audio variants stream-copy the same movie and use different audio filters" {
  let path = "D:/歌/伴奏 1.wav"
  let backing = version_args(path, None)
  let chorus = version_args(path, Some("D:/歌/和声.wav"))
  for args in [backing, chorus] {
    assert_true(args.contains("copy"))
    assert_true(args.contains("on-vocal.mp4"))
    assert_true(args.contains("-shortest"))
    assert_eq(args.count(path), 1)
    assert_false(args.contains("-y"))
  }
  assert_true(chorus.any(arg => arg.contains("amix=")))
  assert_false(backing.any(arg => arg.contains("amix=")))
}

///|
test "alpha coverage detects actual intersections and transparent frames" {
  let a = coverage(
    Bytes::makei(1920 * 1080, i => if i >= 105 && i < 205 { 255 } else { 0 }),
  )
  let b = coverage(
    Bytes::makei(1920 * 1080, i => if i >= 195 && i < 270 { 255 } else { 0 }),
  )
  let empty = coverage(Bytes::make(1920 * 1080, 0))
  assert_eq((a.left, a.right, a.top, a.bottom), (105, 204, 0, 0))
  assert_true(touches(a, a))
  assert_false(touches(a, b))
  assert_false(touches(a, empty))
  assert_eq(empty.bands, 0)
}
