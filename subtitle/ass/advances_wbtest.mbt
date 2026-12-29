///|
test "readings are fitted to Latin advances rather than uniform full-width cells" {
  assert_true(advance("iii", true) < advance("WWW", true))
  assert_eq(advance("星", false), 1000)
  assert_eq(advance("I", true), 330)
  assert_eq(advance("I", false), 293)
  let parts = ruby("I　WWW", { "I": "あい", "WWW": "だぶる" })
  let (centers, widths, total) = reading_widths(parts, true)
  assert_eq(centers, [165, 830, 2702])
  assert_eq(widths, [330, 0, 1620])
  assert_eq(total, 4075)
}

///|
test "unmeasured fonts use a complete reading line for annotated English" {
  let c : @timeline.Cue = {
    start_ms: 0,
    end_ms: 4000,
    marks: [],
    text: "空へ Fly",
  }
  let dict = { "Fly": "ふらい" }
  let s = style("#FFFFFF", "#FEC333", 72, Ruby, font="Custom JP").unwrap()
  let data = render([c], settings=s, dictionary=dict)
  assert_true(data.contains("ふらい"))
  assert_false(data.contains("\\fscy50"))
}
