///|
test "local reading respects Unicode offsets, takes precedence and can be removed" {
  let line = "🌙明日も明日"
  guard @reading.empty_notes().edit(2, line, 5, "明日", "アス")
    is Some(notes) else {
    fail("selection")
  }
  let dictionary = { "明日": "あした", "も明日": "もあした" }
  let parts = @reading.analyze(line, dictionary, pins=notes.on_line(2))
  assert_eq(parts.map(p => p.text), ["🌙", "明日", "も", "明日"])
  assert_eq(parts.map(p => p.kana), ["", "あした", "も", "あす"])
  assert_eq(notes.on_line(1).length(), 0)
  assert_true(notes.edit(2, line, 5, "明日", "hello") is None)
  assert_true(notes.edit(2, line, 5, "夜空", "よぞら") is None)
  assert_true(
    notes.edit(2, line, 5, "明日", "") is Some(n) && n.pins.is_empty(),
  )
}
