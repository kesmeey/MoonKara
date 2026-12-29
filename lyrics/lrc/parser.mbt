///|
/// A one-based source line and a stable diagnostic code.
pub(all) struct Issue {
  line : Int32
  message : String
}

///|
/// An absolute timestamp and the original text up to the next mark.
pub(all) struct Mark {
  start_ms : Int32
  text : String
}

///|
/// Plain LRC has no marks. A trailing enhanced tag supplies an explicit end.
pub(all) struct Entry {
  start_ms : Int32
  text : String
  marks : Array[Mark]
  end_ms : Int32?
  // Empty time tags delimit the previous group without becoming lyrics.
  stop_ms : Int32?
  line : Int32
}

///|
pub(all) struct Document {
  lines : Array[Entry]
  issues : Array[Issue]
}

///|
priv struct Parser {
  doc : Document
  mut offset : Int32?
}

///|
fn digits(field : StringView, limit~ : Int32 = 5) -> Int32? {
  guard !field.is_empty() && field.length() <= limit else { return None }
  let mut value = 0
  for c in field {
    guard c.is_ascii_digit() else { return None }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }
  Some(value)
}

///|
fn compact(tag : StringView) -> Bool {
  tag.length() >= 6 && tag[4:5] == "." && digits(tag[:4]) is Some(_)
}

///|
fn timestamp(tag : StringView) -> Int32? {
  let (minutes, rest) = match tag.split_once(":") {
    Some(pair) => pair
    None if compact(tag) => (tag[:2], tag[2:])
    _ => return None
  }
  guard digits(minutes) is Some(min) else { return None }
  let (seconds, ms) = match rest.split_once(".") {
    None => (rest, 0)
    Some((seconds, fraction)) => {
      guard digits(fraction) is Some(n) else { return None }
      let scale = match fraction.length() {
        1 => 100
        2 => 10
        3 => 1
        _ => return None
      }
      (seconds, n * scale)
    }
  }
  guard seconds.length() == 2 else { return None }
  guard digits(seconds) is Some(sec) else { return None }
  let tail = sec * 1000 + ms
  guard sec < 60 && min <= (@int.MAX_VALUE - tail) / 60000 else { return None }
  Some(min * 60000 + tail)
}

///|
fn parse_offset(field : StringView) -> Int32? {
  let (sign, value) = if field.strip_prefix("-") is Some(rest) {
    (-1, rest)
  } else if field.strip_prefix("+") is Some(rest) {
    (1, rest)
  } else {
    (1, field)
  }
  guard digits(value, limit=7) is Some(ms) && ms <= 3600000 else { return None }
  Some(sign * ms)
}

///|
/// Keep literal angle brackets and spaces by slicing the original string
/// only at timestamp tags. Each slice is measured in UTF-16 code units.
fn parse_marks(text : StringView, start : Int32) -> (Array[Mark], Int32?)? {
  let marks : Array[Mark] = []
  let mut time = start
  let mut from = 0
  for part in text.split("<").drop(1) {
    let tag = part.split_once(">").map(pair => pair.0).unwrap_or(part)
    let prefix = tag.trim_start(chars="+-").iter().next()
    if !(prefix is Some(c) &&
      c.is_ascii_digit() &&
      (tag.contains(":") || compact(tag))) {
      continue
    }
    guard tag.length() < part.length() && timestamp(tag) is Some(ms) else {
      return None
    }
    let open = part.start_offset() - text.start_offset() - 1
    if open == 0 {
      guard ms >= start else { return None }
    } else {
      guard ms > time && open > from else { return None }
      marks.push({ start_ms: time, text: text[from:open].to_owned(), })
    }
    from = open + tag.length() + 2
    time = ms
  }
  if from == text.length() {
    guard !marks.is_empty() else { return None }
    return Some((marks, Some(time)))
  }
  if from > 0 {
    marks.push({ start_ms: time, text: text[from:].to_owned(), })
  }
  Some((marks, None))
}

///|
/// Each valid tag contributes one line. Keep bracketed lyrics such as
/// [合唱] following a timestamp.
fn Parser::parse_line(self : Parser, raw : StringView, line : Int32) -> Unit {
  let doc = self.doc
  let mut rest = raw.trim()
  let starts = []
  let previous_issues = doc.issues.length()
  while rest.strip_prefix("[") is Some(body) {
    guard body.split_once("]") is Some((tag, after)) else {
      doc.issues.push({ line, message: "invalid_timestamp", })
      return
    }
    if timestamp(tag) is Some(ms) {
      starts.push(ms)
    } else if tag.split_once(":") is Some((key, value)) {
      match key.to_lower().to_owned() {
        "ar" | "al" | "ti" | "au" | "by" | "re" | "ve" | "length" | "la" => ()
        "offset" =>
          if self.offset is None && parse_offset(value.trim()) is Some(ms) {
            self.offset = Some(ms)
          } else {
            doc.issues.push({ line, message: "invalid_offset", })
          }
        _ => {
          let numeric = key.iter().next() is Some(c) && c.is_ascii_digit()
          let message = if numeric {
            "invalid_timestamp"
          } else {
            "unsupported_tag"
          }
          doc.issues.push({ line, message, })
        }
      }
    } else if !starts.is_empty() {
      break
    } else {
      doc.issues.push({ line, message: "unsupported_tag", })
      return
    }
    rest = after.trim_start()
  }
  if rest.is_empty() {
    for start_ms in starts {
      doc.lines.push({
        start_ms,
        text: "",
        marks: [],
        end_ms: None,
        stop_ms: None,
        line,
      })
    }
    return
  }
  guard !starts.is_empty() else {
    if doc.issues.length() == previous_issues {
      doc.issues.push({ line, message: "missing_timestamp", })
    }
    return
  }
  guard parse_marks(rest, starts[0]) is Some((marks, end_ms)) else {
    doc.issues.push({ line, message: "invalid_mark", })
    return
  }
  if starts.length() > 1 && !marks.is_empty() {
    doc.issues.push({ line, message: "ambiguous_marks", })
    return
  }
  let text = if marks.is_empty() {
    rest.to_owned()
  } else {
    marks.map(m => m.text).join("")
  }
  for start_ms in starts {
    doc.lines.push({ start_ms, text, marks, end_ms, stop_ms: None, line, })
  }
}

///|
/// Positive offsets advance display. Validate the earliest and latest
/// timestamp before subtracting to avoid wrapping an Int32.
fn apply_offset(doc : Document, offset : Int32) -> Document {
  if offset == 0 {
    return doc
  }
  let lines = []
  for entry in doc.lines {
    let last = match (entry.end_ms, entry.marks.last()) {
      (Some(ms), _) => ms
      (None, Some(mark)) => mark.start_ms
      (None, None) => entry.start_ms
    }
    if entry.text.is_empty() && entry.start_ms < offset {
      continue
    }
    if entry.start_ms < offset || (offset < 0 && last > @int.MAX_VALUE + offset) {
      doc.issues.push({ line: entry.line, message: "offset_out_of_range", })
      continue
    }
    lines.push({
      ..entry,
      start_ms: entry.start_ms - offset,
      marks: entry.marks.map(m => { ..m, start_ms: m.start_ms - offset, }),
      end_ms: entry.end_ms.map(ms => ms - offset),
    })
  }
  doc.issues.mut_view().stable_sort_by((a, b) => a.line.compare(b.line))
  { lines, issues: doc.issues, }
}

///|
/// Normalize the document offset once, including tags after the lyrics.
/// Stable chronological order preserves ties and original source numbers.
pub fn parse(input : String) -> Document {
  let parser : Parser = { doc: { lines: [], issues: [], }, offset: None, }
  for i, raw in input.split("\n") {
    let row = if i == 0 { raw.trim_start(chars="\u{FEFF}") } else { raw }
    parser.parse_line(row, i + 1)
  }
  let doc = apply_offset(parser.doc, parser.offset.unwrap_or(0))
  doc.lines.mut_view().stable_sort_by((a, b) => a.start_ms.compare(b.start_ms))
  // The first empty timestamp after a sung line wins. Resolve equal
  // starts together so a leading blank cannot erase a simultaneous lyric.
  let lines : Array[Entry] = []
  let mut group = 0
  let mut stopped = false
  for item in doc.lines {
    if item.text.is_empty() {
      if stopped || lines.is_empty() {
        continue
      }
      let previous = lines[lines.length() - 1]
      if item.start_ms <= previous.start_ms {
        continue
      }
      for i in group..<lines.length() {
        let entry = lines[i]
        if entry.marks.last() is Some(mark) && mark.start_ms >= item.start_ms {
          doc.issues.push({ line: item.line, message: "invalid_mark", })
          continue
        }
        lines[i] = { ..entry, stop_ms: Some(item.start_ms), }
      }
      stopped = true
    } else {
      if lines.is_empty() || lines[lines.length() - 1].start_ms != item.start_ms {
        group = lines.length()
        stopped = false
      }
      lines.push(item)
    }
  }
  { lines, issues: doc.issues, }
}
