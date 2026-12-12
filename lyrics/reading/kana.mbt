///|
/// Full-width equivalents of U+FF66 through U+FF9D.
let halfwidth : Array[Char] = "をぁぃぅぇぉゃゅょっーあいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわん".to_array()

///|
fn is_kana(c : Char) -> Bool {
  c is ('ぁ'..<='ゖ' | 'ァ'..<='ヶ' | 'ｦ'..<='ﾝ' | 'ー')
}

///|
fn hiragana_char(c : Char) -> Char {
  match c {
    'ァ'..<='ヶ' => (c.to_int() - 0x60).to_char().unwrap()
    'ｦ'..<='ﾝ' => halfwidth[c.to_int() - 'ｦ'.to_int()]
    _ => c
  }
}

///|
/// Consume a base letter and a valid combining dakuten/handakuten as one.
fn letter(chars : Array[Char], start : Int32) -> (Char, Int32) {
  let c = hiragana_char(chars[start])
  let next = start + 1
  let voiced = match chars.get(next) {
    Some('\u3099' | 'ﾞ') =>
      match c {
        'う' => Some('ゔ')
        'か'
        | 'き'
        | 'く'
        | 'け'
        | 'こ'
        | 'さ'
        | 'し'
        | 'す'
        | 'せ'
        | 'そ'
        | 'た'
        | 'ち'
        | 'つ'
        | 'て'
        | 'と'
        | 'は'
        | 'ひ'
        | 'ふ'
        | 'へ'
        | 'ほ' => (c.to_int() + 1).to_char()
        _ => None
      }
    Some('\u309A' | 'ﾟ') if c is ('は' | 'ひ' | 'ふ' | 'へ' | 'ほ') =>
      (c.to_int() + 2).to_char()
    _ => None
  }
  match voiced {
    Some(v) => (v, next + 1)
    None => (c, next)
  }
}

///|
fn hiragana(text : String) -> String {
  let chars = text.to_array()
  let out = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let (c, next) = letter(chars, i)
    out.write_char(c)
    i = next
  }
  out.to_string()
}

///|
/// Convert kana to full-width katakana without changing unrelated text.
pub fn katakana(kana : String) -> String {
  let out = StringBuilder()
  for c in hiragana(kana) {
    if c is ('ぁ'..<='ゖ') {
      out.write_char((c.to_int() + 0x60).to_char().unwrap())
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// A small glide stays with the preceding kana, but っ, ん and ー
/// are independent beats. The returned index counts Unicode scalars.
fn mora(chars : Array[Char], start : Int32) -> (String, Int32) {
  let (c, next) = letter(chars, start)
  if next < chars.length() && !(c is ('ん' | 'っ' | 'ー')) {
    let d = hiragana_char(chars[next])
    if "ぁぃぅぇぉゃゅょゎ".contains_char(d) {
      return (c.to_string() + d.to_string(), next + 1)
    }
  }
  (c.to_string(), next)
}
