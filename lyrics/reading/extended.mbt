///|
/// Each bucket covers a contiguous range of sorted records with the same
/// initial kanji. Record contents stay in one shared string.
priv struct Bucket {
  first : Int32
  mut limit : Int32
  lengths : Array[Int32]
}

///|
priv struct Lexicon {
  data : String
  offsets : Array[Int32]
  groups : Map[Char, Bucket]
}

///|
priv struct Registry {
  mut active : Lexicon?
}

///|
let vocabulary : Registry = { active: None, }

///|
/// Install the generated UTF-8 lexicon once per process (or JS realm).
/// Validation is atomic. Pass an empty string to return to the built-in
/// vocabulary. User dictionaries remain independent of this index.
pub fn install_lexicon(source : String) -> Result[Int32, String] {
  if source.is_empty() {
    vocabulary.active = None
    return Ok(0)
  }
  guard source.length() <= 16000000 else { return Err("invalid_lexicon") }
  let data = if source.contains_char('\r') {
    source.replace_all(old="\r\n", new="\n")
  } else {
    source
  }
  let offsets : Array[Int32] = []
  let groups : Map[Char, Bucket] = Map([])
  let mut previous : StringView = ""
  let mut pos = 0
  for line in data.split("\n") {
    if pos == data.length() {
      break
    }
    guard line.length() <= 73 &&
      line.split_once("\t") is Some((word, kana)) &&
      word.length() <= 24 &&
      word.get_char(0) is Some(initial) &&
      is_han(initial) &&
      word.lexical_compare(previous) > 0 &&
      !kana.is_empty() &&
      kana.length() <= 48 &&
      !kana.has_prefix("ー") else {
      return Err("invalid_lexicon")
    }
    // The generator only emits BMP characters, so UTF-16 lengths equal
    // scalar lengths used during matching, even next to emoji in lyrics.
    for c in word {
      if !(c
        is ('一'..<='龯'
        | '々'
        | '〇'
        | '〆'
        | 'ぁ'..<='ゖ'
        | 'ァ'..<='ヶ'
        | 'ー')) {
        return Err("invalid_lexicon")
      }
    }
    for c in kana {
      if !(c is ('ぁ'..<='ゖ' | 'ー')) {
        return Err("invalid_lexicon")
      }
    }
    let group = groups.get_or_init(initial, fn() {
      { first: offsets.length(), limit: offsets.length(), lengths: [], }
    })
    if !group.lengths.contains(word.length()) {
      group.lengths.push(word.length())
    }
    group.limit += 1
    offsets.push(pos)
    pos += line.length() + 1
    previous = word
  }
  let size = offsets.length()
  offsets.push(pos)
  for bucket in groups.values() {
    bucket.lengths.sort_by((a, b) => b.compare(a))
  }
  vocabulary.active = Some({ data, offsets, groups, })
  Ok(size)
}

///|
/// Search only candidates longer than any hand-curated match at this
/// position. The tab sorts before all valid continuation characters, so
/// binary search distinguishes a word from longer compounds sharing it.
fn lookup_extended(
  chars : Array[Char],
  start : Int32,
  fallback : (String, Int32)?,
) -> (String, Int32)? {
  guard vocabulary.active is Some(index) &&
    index.groups.get(chars[start]) is Some(group) else {
    return fallback
  }
  for length in group.lengths {
    if length > chars.length() - start {
      continue
    }
    let end = start + length
    if fallback is Some((_, stop)) && end <= stop {
      break
    }
    let needle = String::from_array(chars[start:end]) + "\t"
    let mut left = group.first
    let mut right = group.limit
    while left < right {
      let mid = (left + right) / 2
      let line = index.data[index.offsets[mid]:index.offsets[mid + 1] - 1]
      if line.strip_prefix(needle[:]) is Some(kana) {
        return Some((kana.to_owned(), end))
      }
      if line.lexical_compare(needle[:]) < 0 {
        left = mid + 1
      } else {
        right = mid
      }
    }
  }
  fallback
}
