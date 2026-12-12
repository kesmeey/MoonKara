///|
/// The hiragana block U+3041..U+3096, in code point order.
let singles : Array[String] = [
  "a", "a", "i", "i", "u", "u", "e", "e", "o", "o", "ka", "ga", "ki", "gi", "ku",
  "gu", "ke", "ge", "ko", "go", "sa", "za", "shi", "ji", "su", "zu", "se", "ze",
  "so", "zo", "ta", "da", "chi", "ji", "tsu", "tsu", "zu", "te", "de", "to", "do",
  "na", "ni", "nu", "ne", "no", "ha", "ba", "pa", "hi", "bi", "pi", "fu", "bu", "pu",
  "he", "be", "pe", "ho", "bo", "po", "ma", "mi", "mu", "me", "mo", "ya", "ya", "yu",
  "yu", "yo", "yo", "ra", "ri", "ru", "re", "ro", "wa", "wa", "wi", "we", "o", "n",
  "vu", "ka", "ke",
]

///|
fn single(c : Char) -> String {
  if c is ('ぁ'..<='ゖ') {
    singles[c.to_int() - 'ぁ'.to_int()]
  } else {
    c.to_string()
  }
}

///|
fn combined(c : Char, d : Char) -> String? {
  if d is ('ゃ' | 'ゅ' | 'ょ' | 'ぇ') {
    let onset = match c {
      'き' => "ky"
      'ぎ' => "gy"
      'し' => "sh"
      'じ' | 'ぢ' => "j"
      'ち' => "ch"
      'に' => "ny"
      'ひ' => "hy"
      'び' => "by"
      'ぴ' => "py"
      'み' => "my"
      'り' => "ry"
      'ふ' if d != 'ぇ' => "fy"
      'ゔ' if d != 'ぇ' => "vy"
      'て' if d == 'ゅ' => "ty"
      'で' if d == 'ゅ' => "dy"
      _ => ""
    }
    if !onset.is_empty() {
      let vowel = match d {
        'ゃ' => "a"
        'ゅ' => "u"
        'ょ' => "o"
        _ => "e"
      }
      return Some(onset + vowel)
    }
  }
  let base = match (c, d) {
    ('い', 'ぇ') => "y"
    ('う', 'ぃ' | 'ぇ' | 'ぉ') => "w"
    ('く', 'ぁ' | 'ぃ' | 'ぇ' | 'ぉ' | 'ゎ') => "kw"
    ('ぐ', 'ぁ' | 'ぃ' | 'ぇ' | 'ぉ' | 'ゎ') => "gw"
    ('す', 'ぃ') => "s"
    ('ず', 'ぃ') => "z"
    ('つ', 'ぁ' | 'ぃ' | 'ぇ' | 'ぉ') => "ts"
    ('て', 'ぃ') | ('と', 'ぅ') => "t"
    ('で', 'ぃ') | ('ど', 'ぅ') => "d"
    ('ふ', 'ぁ' | 'ぃ' | 'ぇ' | 'ぉ') => "f"
    ('ゔ', 'ぁ' | 'ぃ' | 'ぇ' | 'ぉ') => "v"
    _ => return None
  }
  Some(base + (if d == 'ゎ' { "a" } else { single(d) }))
}

///|
/// Hepburn-style spelling for display. Long marks repeat a preceding
/// vowel. Preserve the original spelling and case of other scripts.
pub fn romaji(kana : String) -> String {
  let chars = hiragana(kana).to_array()
  let out = StringBuilder()
  let mut vowel : Char? = None
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    let next = chars.get(i + 1)
    if c == 'ー' {
      out.write_char(vowel.unwrap_or(c))
      i += 1
      continue
    }
    vowel = None
    if !(c is ('ぁ'..<='ゖ')) {
      out.write_char(c)
      i += 1
      continue
    }
    if next is Some(d) && d is ('ぁ'..<='ゖ') {
      let onset = single(d).get_char(0).unwrap()
      if c == 'ん' && "aeiouy".contains_char(onset) {
        out.write_string("n'")
        i += 1
        continue
      }
      if c == 'っ' && !"aeioun".contains_char(onset) {
        out.write_char(if onset == 'c' { 't' } else { onset })
        i += 1
        continue
      }
    }
    let spelling = if next is Some(d) && combined(c, d) is Some(joined) {
      i += 1
      joined
    } else {
      single(c)
    }
    out.write_string(spelling)
    if c != 'ん' {
      vowel = spelling.get_char(spelling.length() - 1)
    }
    i += 1
  }
  out.to_string()
}
