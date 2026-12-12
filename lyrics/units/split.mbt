///|
fn latin_or_digit(c : Char) -> Bool {
  c.is_ascii_alphabetic() ||
  c.is_ascii_digit() ||
  c
  is ('À'..<='Ö'
  | 'Ø'..<='ö'
  | 'ø'..<='ɏ'
  | 'Ａ'..<='Ｚ'
  | 'ａ'..<='ｚ'
  | '０'..<='９')
}

///|
fn punctuation(c : Char) -> Bool {
  c.is_whitespace() ||
  c.is_ascii_punctuation() ||
  c
  is ('\u2000'..<='\u206F'
  | '！'..<='／'
  | '：'..<='＠'
  | '［'..<='｀'
  | '｛'..<='･'
  | '、'..<='〃'
  | '〈'..<='】'
  | '〔'..<='〟'
  | '・'
  | '♪'
  | '♫')
}

///|
fn extension(c : Char) -> Bool {
  c
  is ('\u0300'..<='\u036F'
  | '\u1AB0'..<='\u1AFF'
  | '\u1DC0'..<='\u1DFF'
  | '\u20D0'..<='\u20FF'
  | '\uFE00'..<='\uFE0F'
  | '\uFE20'..<='\uFE2F'
  | '\u{E0100}'..<='\u{E01EF}'
  | '🏻'..<='🏿'
  | '\u3099'
  | '\u309A'
  | 'ﾞ'
  | 'ﾟ')
}

///|
/// Keep common combining marks, flag pairs and joined emoji together.
fn cluster_end(chars : Array[Char], start : Int32) -> Int32 {
  let n = chars.length()
  let mut i = start + 1
  if chars[start] is ('🇦'..<='🇿') &&
    i < n &&
    chars[i] is ('🇦'..<='🇿') {
    i += 1
  }
  while i < n {
    if extension(chars[i]) {
      i += 1
    } else if chars[i] == '\u200D' && i + 1 < n {
      i += 2
    } else {
      break
    }
  }
  i
}

///|
fn unit_end(chars : Array[Char], start : Int32) -> Int32 {
  let n = chars.length()
  let mut i = cluster_end(chars, start)
  if latin_or_digit(chars[start]) {
    while i < n {
      if chars[i] is ('\'' | '’' | '＇') &&
        i + 1 < n &&
        latin_or_digit(chars[i + 1]) {
        i += 1
      }
      if !latin_or_digit(chars[i]) {
        break
      }
      i = cluster_end(chars, i)
    }
  } else if chars[start] is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ' | 'ｦ'..<='ﾝ') &&
    i < n &&
    "ぁぃぅぇぉゃゅょゎァィゥェォャュョヮｧｨｩｪｫｬｭｮ".contains_char(
      chars[i],
    ) {
    i = cluster_end(chars, i)
  }
  i
}

///|
/// Group untimed lyrics into editable display units. Kanji stay as written,
/// without guessing their readings. Joining the units recovers the input.
pub fn split(text : String) -> Array[String] {
  let chars = text.to_array()
  let n = chars.length()
  let units = []
  let mut i = 0
  let mut start = 0
  while i < n {
    if punctuation(chars[i]) {
      i = cluster_end(chars, i)
      continue
    }
    i = unit_end(chars, i)
    // Whitespace and closing marks follow a unit, opening marks lead the next.
    while i < n &&
          punctuation(chars[i]) &&
          !"([{（［｛「『【〈《〔｢“‘".contains_char(chars[i]) {
      i = cluster_end(chars, i)
    }
    units.push(String::from_array(chars[start:i]))
    start = i
  }
  if start < n {
    let tail = String::from_array(chars[start:n])
    if units.is_empty() {
      units.push(tail)
    } else {
      units[units.length() - 1] += tail
    }
  }
  units
}
