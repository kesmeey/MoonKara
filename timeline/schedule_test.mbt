///|
test "parallel lines use the next distinct start and survive a long rest" {
  let lines : Array[@timeline.Line] = [
    { start_ms: 1000, text: "ひかり", },
    { start_ms: 1000, text: "こだま", },
    { start_ms: 2200, text: "響く", },
    { start_ms: 12000, text: "もう一度", },
  ]
  guard @timeline.schedule(lines) is Ok(cues) else { fail("schedule failed") }
  assert_eq(cues.length(), 4)
  assert_eq(cues[0].end_ms, 2200)
  assert_eq(cues[1].end_ms, 2200)
  assert_eq(cues[1].text, "こだま")
  assert_eq(cues[2].end_ms, 6200)
  assert_eq(cues[3].end_ms, 16000)
}

///|
test "reject invalid starts and avoid millisecond overflow" {
  let a : @timeline.Line = { start_ms: 30, text: "夜", }
  let b : @timeline.Line = { start_ms: 10, text: "朝", }
  assert_true(@timeline.schedule([a, b]) is Err(10))
  assert_true(@timeline.schedule([{ ..a, start_ms: -1, }]) is Err(_))
  let late = { ..a, start_ms: 2147483646, }
  guard @timeline.schedule([late]) is Ok(cues) else { fail("schedule failed") }
  assert_eq(cues[0].end_ms, 2147483647)
}
