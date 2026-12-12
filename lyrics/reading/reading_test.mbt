///|
fn read(text : String, words : Map[String, String]) -> String {
  @reading.analyze(text, words)
  .map(s => if s.kana.is_empty() { s.text } else { s.kana })
  .join("")
}

///|
test "all four Japanese sample rows and the title round-trip through the vocabulary" {
  let words : Map[String, String] = Map([])
  for
    pair in [
      ("星の帰り道", "ほしのかえりみち"),
      (
        "夜空に小さな星ひとつ", "よぞらにちいさなほしひとつ",
      ),
      ("踏切の音が遠くなる", "ふみきりのおとがとおくなる"),
      (
        "ポケットの中の鍵を鳴らして", "ぽけっとのなかのかぎをならして",
      ),
      ("あの坂をのぼろう", "あのさかをのぼろう"),
    ] {
    let (text, kana) = pair
    let segments = @reading.analyze(text, words)
    assert_eq(segments.map(s => s.text).join(""), text)
    assert_eq(segments.map(s => s.kana).join(""), kana)
    assert_true(segments.all(s => !s.unknown))
  }
}

///|
test "longest matching user words override compounds and accept katakana" {
  let tsv = "\u{FEFF} # 読み\r\n\r\n 明日 \t アス \r\n明日へ\tあすえ\n星\tホシ\n夜\tヨ\n"
  guard @reading.dictionary(tsv) is Ok(words) else { fail("dictionary") }
  assert_eq(words["明日"], "あす")
  assert_eq(
    read("明日へ、明日も星", words),
    "あすえ、あすもほし",
  )
  assert_eq(read("夜空", words), "よそら")
  assert_eq(read("夜空", Map([])), "よぞら")
  assert_eq(
    read("夕焼けと月明かり", Map([])),
    "ゆうやけとつきあかり",
  )
  assert_eq(read("開けて、開く", Map([])), "あけて、ひらく")
}

///|
test "custom words can start on supplementary code points and fall back to shorter prefixes" {
  let words : Map[String, String] = {
    "𠮷": "よし",
    "𠮷田": "よしだ",
    "𠮷田さん": "よしださん",
    "朝": "アサ",
  }
  let segments = @reading.analyze("𠮷田と𠮷田さんの朝", words)
  assert_eq(segments.map(s => s.text), [
    "𠮷田", "と", "𠮷田さん", "の", "朝",
  ])
  assert_eq(
    segments.map(s => s.kana).join(""),
    "よしだとよしださんのあさ",
  )
}

///|
test "invalid dictionaries return the original source row" {
  assert_true(@reading.dictionary("") is Ok(_))
  assert_true(@reading.dictionary(" \n# 空\n　") is Ok(_))
  for
    bad in [
      "空", "\tそら", "空\t", "空\t　", "空\tよぞら\tそら", "空\tそら\t",
      "空\t空", "空\t1", "空\tー", "空\t\u3099", " 星\tほし",
    ] {
    assert_true(
      @reading.dictionary("# 歌詞\n星\tほし\n\n\{bad}") is Err(4),
    )
  }
}

///|
test "unknown Han is reviewable and punctuation, identifiers, emoji keep their exact surface" {
  let row = "  星 №7 🎤 A12〈龘\u{20000}〉…　きょう！"
  let parts = @reading.analyze(row, Map([]))
  assert_eq(parts.map(s => s.text).join(""), row)
  assert_eq(parts.filter(s => s.unknown).map(s => s.text), ["龘", "\u{20000}"])
  assert_true(parts.filter(s => s.unknown).all(s => s.kana.is_empty()))
  assert_eq(
    read(row, Map([])),
    "  ほし №7 🎤 A12〈龘\u{20000}〉…　きょう！",
  )
  assert_eq(@reading.analyze("", Map([])).length(), 0)
  guard @reading.dictionary("龘\tとう") is Ok(words) else {
    fail("dictionary")
  }
  assert_eq(read("龘", words), "とう")
}

///|
test "half-width and combining marks normalize without changing segmentation surfaces" {
  let line = "ｷﾞｭｯとか\u3099んは\u309Aれ、ティー"
  let segments = @reading.analyze(line, Map([]))
  assert_eq(segments.map(s => s.text).join(""), line)
  assert_eq(segments.map(s => s.kana), [
    "ぎゅ", "っ", "と", "が", "ん", "ぱ", "れ", "", "てぃ", "ー",
  ])
  assert_eq(@reading.katakana(line), "ギュットガンパレ、ティー")
  assert_eq(
    @reading.katakana("う\u3099ぃおら、星★"),
    "ヴィオラ、星★",
  )
  assert_eq(@reading.katakana("ｦｯｧﾜﾝ"), "ヲッァワン")
}

///|
test "romaji handles contracted sounds, long marks, gemination and syllabic n" {
  for
    pair in [
      ("きょうもきっと", "kyoumokitto"),
      ("しんよう、しんあい", "shin'you、shin'ai"),
      ("まっちゃ、いっしょ", "matcha、issho"),
      ("パーティー", "paatii"),
      ("キャッチ、チョコ", "kyatchi、choko"),
      ("ｷﾞｭｯと", "gyutto"),
      ("ヴァイオリン", "vaiorin"),
      ("みゅーじっく", "myuujikku"),
      ("んっ", "ntsu"),
      ("ん、あおい", "n、aoi"),
      ("夜 A12 ☁ー", "夜 A12 ☁ー"),
      ("をわゐゑゔゕゖ", "owawiwevukake"),
      ("", ""),
    ] {
    assert_eq(@reading.romaji(pair.0), pair.1)
  }
}
