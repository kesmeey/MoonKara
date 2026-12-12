///|
test "small vowels and glides join kana while っ, ん and long vowels get their own beat" {
  assert_eq(@units.split("きっと、きょうも"), [
    "き", "っ", "と、", "きょ", "う", "も",
  ])
  assert_eq(@units.split("パーティーへ行こう"), [
    "パ", "ー", "ティ", "ー", "へ", "行", "こ", "う",
  ])
  assert_eq(@units.split("か\u3099んばって！"), [
    "か\u3099", "ん", "ば", "っ", "て！",
  ])
  assert_eq(@units.split("ｷﾞｭｯと"), ["ｷﾞｭ", "ｯ", "と"])
}

///|
test "Latin identifiers, numbers and internal apostrophes form words" {
  assert_eq(@units.split("A12 B'3 C’4 Ｄ５"), [
    "A12 ", "B'3 ", "C’4 ", "Ｄ５",
  ])
  assert_eq(@units.split("月A\u0301bcと星"), [
    "月", "A\u0301bc", "と", "星",
  ])
}

///|
test "opening punctuation leads its phrase and combining sequences stay intact" {
  assert_eq(@units.split("  空「青いね」　夜！"), [
    "  空", "「青", "い", "ね」　", "夜！",
  ])
  assert_eq(@units.split("歌👩🏽‍🎤🇯🇵🌠星\u{E0100}"), [
    "歌", "👩🏽‍🎤", "🇯🇵", "🌠", "星\u{E0100}",
  ])
  assert_eq(@units.split("星#️⃣空"), ["星#️⃣", "空"])
}

///|
test "split and rejoin preserve empty lines and unmatched punctuation" {
  assert_eq(@units.split(""), [])
  assert_eq(@units.split("　♪… "), ["　♪… "])
  for
    text in [
      "（", "空「", "  星  ", "A'B' ", "「いつか」\r\n またね", "❤️‍🔥",
      "１️⃣",
    ] {
    let parts = @units.split(text)
    assert_eq(parts.join(""), text)
    for part in parts {
      assert_false(part.is_empty())
    }
  }
}
