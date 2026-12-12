///|
/// A one-based source line and a stable diagnostic code.
pub(all) struct Issue {
  line : Int32
  message : String
}

///|
pub(all) struct Document {
  lines : Array[@timeline.Line]
  issues : Array[Issue]
}

///|
/// Fields are bounded to five digits before conversion.
fn digits(field : StringView) -> Int32? {
  guard !field.is_empty() && field.length() <= 5 else { return None }
  let mut value = 0
  for c in field {
    guard c.is_ascii_digit() else { return None }
    value = value * 10 + (c.to_int() - '0'.to_int())
  }
  Some(value)
}

///|
fn timestamp(tag : StringView) -> Int32? {
  guard tag.split_once(":") is Some((minutes, rest)) else { return None }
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
  guard sec < 60 && min <= (2147483647 - tail) / 60000 else { return None }
  Some(min * 60000 + tail)
}

///|
/// Each valid tag contributes one line. Keep bracketed lyrics such as
/// [合唱] following a timestamp. Enhanced LRC needs a different data model.
fn parse_line(raw : StringView, line : Int32, doc : Document) -> Unit {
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
    } else if tag.split_once(":") is Some((key, _)) {
      match key.to_lower().to_owned() {
        "ar" | "al" | "ti" | "au" | "by" | "re" | "ve" | "length" | "la" => ()
        "offset" => doc.issues.push({ line, message: "unsupported_offset", })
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
    return
  }
  guard !starts.is_empty() else {
    if doc.issues.length() == previous_issues {
      doc.issues.push({ line, message: "missing_timestamp", })
    }
    return
  }
  for part in rest.split("<").drop(1) {
    if part.split_once(">") is Some((tag, _)) && timestamp(tag) is Some(_) {
      doc.issues.push({ line, message: "unsupported_tag", })
      return
    }
  }
  let text = rest.to_owned()
  for start_ms in starts {
    doc.lines.push({ start_ms, text, })
  }
}

///|
/// Parse line-level LRC in chronological order, preserving ties.
/// Offset tags are reported and leave the original timestamps unchanged.
pub fn parse(input : String) -> Document {
  let doc : Document = { lines: [], issues: [], }
  for i, raw in input.split("\n") {
    let row = if i == 0 { raw.trim_start(chars="\u{FEFF}") } else { raw }
    parse_line(row, i + 1, doc)
  }
  doc.lines.mut_view().stable_sort_by((a, b) => a.start_ms.compare(b.start_ms))
  doc
}
