///|
test "extended readings choose compounds, conjugations and curated ties" {
  defer ignore(@reading.install_lexicon(""))
  let lexicon = "明日\tあす\r\n星\tせい\r\n星座\tせいざ\r\n星雲\tせいうん\r\n輝い\tかがやい\r\n輝く\tかがやく"
  assert_true(@reading.install_lexicon(lexicon) is Ok(6))
  let row = "星雲と星の輝いた明日"
  let parts = @reading.analyze(row, Map([]))
  assert_eq(parts.map(s => s.text), [
    "星雲", "と", "星", "の", "輝い", "た", "明日",
  ])
  assert_eq(
    parts.map(s => s.kana).join(""),
    "せいうんとほしのかがやいたあした",
  )
  assert_eq(read("輝く星雲", Map([])), "かがやくせいうん")
  assert_eq(read("星雲", { "星": "せい" }), "せいくも")
  assert_eq(read("星雲", { "星雲": "ネビュラ" }), "ねびゅら")
  assert_true(@reading.install_lexicon("") is Ok(0))
  assert_eq(read("星雲", Map([])), "ほしくも")
}

///|
test "sorted records handle short neighbors, shared prefixes and emoji" {
  defer ignore(@reading.install_lexicon(""))
  let lexicon = "蜃気楼\tしんきろう\n駅弁\tえきべん\n駅舎\tえきしゃ\n駅長\tえきちょう\n"
  assert_true(@reading.install_lexicon(lexicon) is Ok(4))
  let row = "🎤蜃気楼の駅長と駅舎で駅弁𠮷"
  let parts = @reading.analyze(row, Map([]))
  assert_eq(parts.map(s => s.text).join(""), row)
  assert_eq(
    parts.map(s => s.kana).join(""),
    "しんきろうのえきちょうとえきしゃでえきべん",
  )
  assert_eq(parts.filter(s => s.unknown).map(s => s.text), ["𠮷"])
  assert_eq(read("蜃気", Map([])), "蜃気")
  assert_true(@reading.install_lexicon("凪\tなぎ") is Ok(1))
  assert_eq(read("凪と蜃気楼", Map([])), "なぎと蜃気楼")
}

///|
test "malformed extended data cannot replace the active lexicon" {
  defer ignore(@reading.install_lexicon(""))
  assert_true(@reading.install_lexicon("凪\tなぎ\n") is Ok(1))
  for
    bad in [
      "\n", "凪\tなぎ\n\n", "凪\tなぎ\n凪\tなぎ", "星\tほし\n凪\tなぎ",
      "星", "\tなぎ", "凪\t", "凪\tなぎ\t", "凪\tなぎ\r", "凪\tーぎ",
      "凪\tナギ", "凪\tな1", "𠮷\tよし", "うみ\tうみ", "凪♪\tなぎ",
      "一二三四五六七八九十一二三四五六七八九十一二三四五\tいち",
    ] {
    assert_true(@reading.install_lexicon(bad) is Err("invalid_lexicon"))
  }
  assert_eq(read("凪", Map([])), "なぎ")
}
