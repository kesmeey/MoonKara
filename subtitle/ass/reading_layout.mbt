///|
/// Annotation timing is derived from the existing marks. It is never
/// written back to the lyrics, even if a word spans several marks.
pub struct ReadingInk {
  text : String
  unit : Int32
  start_ms : Int32
  end_ms : Int32
}

///|
/// Coordinates are in thousandths of one full-width cell. The browser
/// anchors to the actual ruby base; ASS uses the matching advances.
pub struct ReadingRun {
  text : String
  kana : String
  left : Int32
  scale : Int32
  shift : Int32
  ink : Array[ReadingInk]
}

///|
pub struct ReadingLine {
  inline : Bool
  runs : Array[ReadingRun]
  width : Int32
}

///|
/// Preserve a compound reading unless a unique literal kana bridge
/// separates two ideographs. No guesses based on kanji count alone.
fn split_bridge(
  part : @reading.Segment,
  parts : Array[@reading.Segment],
) -> Unit {
  let text = part.text
  let kana = part.kana
  if kana.is_empty() ||
    text.length() < 3 ||
    kana.length() < 3 ||
    text.length() > 128 ||
    kana.length() > 256 {
    parts.push(part)
    return
  }
  let mut at = 0
  let mut from = 0
  let mut i = 0
  while i < text.length() {
    if !(text.get_char(i) is Some('ぁ'..<='ゖ' | 'ァ'..<='ヶ' | 'ー')) {
      i += 1
      continue
    }
    let start = i
    while i < text.length() &&
          text.get_char(i) is Some('ぁ'..<='ゖ' | 'ァ'..<='ヶ' | 'ー') {
      i += 1
    }
    if start == at || i == text.length() {
      continue
    }
    let bridge = text[start:i].to_owned()
    let key = @reading.katakana(bridge)
    let mut found = -1
    for j in (from + 1)..<(kana.length() - bridge.length()) {
      if @reading.katakana(kana[j:j + bridge.length()].to_owned()) == key {
        if found >= 0 {
          found = -1
          break
        }
        found = j
      }
    }
    if found < 0 {
      continue
    }
    parts.push({
      text: text[at:start].to_owned(),
      kana: kana[from:found].to_owned(),
      unknown: false,
    })
    parts.push({ text: bridge, kana: "", unknown: false, })
    at = i
    from = found + bridge.length()
  }
  parts.push({
    text: text[at:].to_owned(),
    kana: kana[from:].to_owned(),
    unknown: part.unknown,
  })
}

///|
/// Compute the annotation widths together. Allow up to a quarter cell
/// of overhang on each side, then reserve a gutter between neighbours.
/// No extra characters or spaces are added to the sung text.
fn reading_widths(
  parts : Array[@reading.Segment],
  bold : Bool,
) -> (Array[Int32], Array[Int32], Int32) {
  let full = parts.map(p => advance(p.text, bold))
  let mut total = 0
  for w in full {
    total += w
  }
  let centers = []
  let widths = []
  let mut x = 0
  let mut prev = -1
  for i, p in parts {
    let mid = x + full[i] / 2
    centers.push(mid)
    x += full[i]
    if p.kana.is_empty() {
      widths.push(0)
      continue
    }
    let want = (p.kana.char_length() *
    (if p.kana.char_length() > 1 { 540 } else { 500 })).min(full[i] + 500)
    let mut w = want.min(2 * mid).min(2 * (total - mid))
    if prev >= 0 {
      let sum = widths[prev] + w
      let dist = mid - centers[prev]
      let gutter = (dist / 3).min(280)
      // A crowded pair can borrow up to .08em of the empty outer side.
      // Keep centres fixed where no extra space is needed or available.
      if i == prev + 1 && sum > 2 * (dist - gutter) {
        let delta = ((sum - 2 * (dist - gutter)) / 4).min(80)
        if prev > 0 && parts[prev - 1].kana.is_empty() && full[prev - 1] >= 700 {
          centers[prev] -= delta
        }
        if i + 1 < parts.length() &&
          parts[i + 1].kana.is_empty() &&
          full[i + 1] >= 700 {
          centers[i] += delta
        }
      }
      let room = 2 * (centers[i] - centers[prev] - gutter)
      if sum > room {
        let prior = (widths[prev].to_double() *
        room.to_double() /
        sum.to_double()).to_int()
        widths[prev] = prior
        w = room - prior
      }
    }
    widths.push(w)
    prev = i
  }
  (centers, widths, total)
}

///|
pub fn mark_time(cue : @timeline.Cue, index : Int32, offset : Int32) -> Int32 {
  let mark = cue.marks[index]
  let end = cue.unit_end(index)
  if offset <= 0 {
    return mark.start_ms
  }
  if offset >= mark.text.length() {
    return end
  }
  let width = advance(mark.text, true).max(1)
  let left = advance(mark.text[:offset].to_owned(), true)
  mark.start_ms +
  ((end - mark.start_ms).to_double() * left.to_double() / width.to_double())
  .round()
  .to_int()
}

///|
/// A reading for part of a mark gets just that part of a sweep. Step
/// and focus follow the entire mark, exactly as the base text does.
fn reading_ink(
  cue : @timeline.Cue,
  effect : Effect,
  part : @reading.Segment,
  start : Int32,
  first : Int32,
  unit : Int32,
) -> Array[ReadingInk] {
  if part.kana.is_empty() || cue.marks.is_empty() {
    return []
  }
  let chars = part.kana.to_array()
  let end = start + part.text.length()
  let mut left = first
  let mut n = 0
  let fragments = []
  let mut first_unit = unit
  let mut from = mark_time(cue, unit, start - left)
  for j in unit..<cue.marks.length() {
    let stop = (left + cue.marks[j].text.length()).min(end)
    let mut count = if stop == end {
      chars.length()
    } else {
      let portion = (stop - start).to_double() / part.text.length().to_double()
      (portion * chars.length().to_double())
      .round()
      .to_int()
      .min(chars.length() - 1)
    }
    // Keep small kana with the preceding base syllable.
    if count > n &&
      count < chars.length() &&
      "ゃゅょぁぃぅぇぉ".contains_char(chars[count]) {
      count = if count + 1 < chars.length() { count + 1 } else { count - 1 }
    }
    if count > n {
      let until = mark_time(cue, j, stop - left)
      fragments.push(ReadingInk::{
        text: String::from_array(chars[n:count]),
        unit: first_unit,
        start_ms: if effect is Sweep {
          from
        } else {
          cue.marks[first_unit].start_ms
        },
        end_ms: if effect is Sweep {
          until
        } else {
          cue.unit_end(j)
        },
      })
      n = count
      first_unit = j + 1
      from = until
    }
    if stop == end {
      break
    }
    left = stop
  }
  fragments
}

///|
/// Prepare one shared layout for preview, native exports and browser downloads.
/// Dual uses this for the top band; its lower romaji is laid out separately.
pub fn reading_line(
  cue : @timeline.Cue,
  settings : Style,
  dictionary : Map[String, String],
  pins~ : Array[@reading.Pin] = [],
) -> ReadingLine {
  let empty : ReadingLine = { inline: false, runs: [], width: 0, }
  if settings.guide is (Off | Romaji) {
    return empty
  }
  let bold = !cue.marks.is_empty()
  let mut parts = []
  let mut inline = false
  let mut centers = []
  let mut sizes = []
  let mut width = 0
  if settings.guide is (Ruby | Dual) {
    for p in ruby(cue.text, dictionary, pins~) {
      split_bridge(p, parts)
    }
    if !parts.any(p => !p.kana.is_empty()) {
      return empty
    }
    let unknown = settings.font.to_lower() != "noto sans cjk jp" &&
      parts.any(p => {
        !p.kana.is_empty() && p.text.iter().any(c => c.is_ascii_alphabetic())
      })
    if !unknown && ruby_fits(cue.text, parts, settings.size) {
      let (at, w, total) = reading_widths(parts, bold)
      inline = true
      for i, p in parts {
        if w[i] < p.kana.char_length() * 190 {
          inline = false
          break
        }
      }
      centers = at
      sizes = w
      width = total
    }
  }
  if !inline {
    let original = @reading.analyze(cue.text, dictionary, pins~)
    if !original.any(p => !p.kana.is_empty()) {
      return empty
    }
    parts = original.map(p => {
      let kana = if p.kana.is_empty() { p.text } else { p.kana }
      {
        ..p,
        kana: if settings.guide is Katakana {
          @reading.katakana(kana)
        } else {
          kana
        },
      }
    })
  }
  let runs = []
  let mut origin = 0
  let mut pos = 0
  let mut first = 0
  let mut unit = 0
  for i, p in parts {
    while unit < cue.marks.length() &&
          first + cue.marks[unit].text.length() <= pos {
      first += cue.marks[unit].text.length()
      unit += 1
    }
    let count = p.kana.char_length()
    let scale = if inline && count > 0 { sizes[i] / count } else { 0 }
    let left = if inline { centers[i] - scale * count / 2 } else { 0 }
    let ink = if unit < cue.marks.length() {
      reading_ink(cue, settings.effect, p, pos, first, unit)
    } else {
      []
    }
    let w = advance(p.text, bold)
    let shift = if inline { centers[i] - origin - w / 2 } else { 0 }
    runs.push(ReadingRun::{
      text: p.text,
      kana: p.kana,
      left,
      scale,
      shift,
      ink,
    })
    origin += w
    pos += p.text.length()
  }
  { inline, runs, width, }
}
