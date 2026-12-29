///|
test "readings are fitted to Latin advances rather than uniform full-width cells" {
  assert_true(advance("iii", true) < advance("WWW", true))
  assert_eq(advance("星", false), 1000)
  assert_eq(advance("I", true), 330)
  assert_eq(advance("I", false), 293)
  let data : StringBuilder = StringBuilder()
  let parts = ruby("I　WWW", { "I": "あい", "WWW": "だぶる" })
  ruby_markup(data, parts, defaults(guide=Ruby), true)
  let result = data.to_string()
  assert_true(result.contains("\\fscx16.5}あい"))
  assert_true(result.contains("\\fscx62.2}　"))
  assert_true(result.contains("\\fscx50}だぶる"))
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
