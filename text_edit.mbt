///|
/// Bound allocation before expanding a short match into many copies of a
/// long replacement. One time tag takes at most 14 UTF-16 code units.
const EDIT_LIMIT : Int32 = 1048576

///|
/// Canonical LRC alone is not enough: a literal replacement could generate
/// a valid timestamp that turns one piece into two on the next import.
fn Project::safe_edit(self : Project) -> Bool {
  guard from_lrc(self.to_lrc()) is Ok(copy) &&
    copy.cues.length() == self.cues.length() else {
    return false
  }
  for i, cue in self.cues {
    let other = copy.cues[i]
    guard cue.text == other.text &&
      cue.start_ms == other.start_ms &&
      cue.end_ms == other.end_ms &&
      cue.marks.length() == other.marks.length() else {
      return false
    }
    for j, mark in cue.marks {
      let m = other.marks[j]
      guard mark.text == m.text && mark.start_ms == m.start_ms else {
        return false
      }
    }
  }
  true
}

///|
/// A parallel line shares its source's display window and vocal onset.
/// A single explicit unit preserves the release even across long pauses.
pub fn Project::parallel_text(
  self : Project,
  input : String,
) -> Result[Project, String] {
  guard input.length() <= EDIT_LIMIT else { return Err("size") }
  let lines : Array[StringView] = []
  let mut remaining = EDIT_LIMIT
  for raw in input.split("\n") {
    let line = raw.trim(chars=" \t\r　\u{FEFF}")
    if line.is_empty() {
      continue
    }
    guard lines.length() < self.cues.length() &&
      !line.contains_char('\r') &&
      !line.contains_char('\u0000') &&
      !line.contains_char('[') &&
      !line.contains_char('<') else {
      return Err("invalid")
    }
    remaining -= line.length() + 43
    guard remaining >= 0 else { return Err("size") }
    lines.push(line)
  }
  guard lines.length() == self.cues.length() else { return Err("invalid") }
  let cues : Array[@timeline.Cue] = self.cues.mapi((i, cue) => {
    let start_ms = match cue.marks.get(0) {
      Some(m) => m.start_ms
      None => cue.start_ms
    }
    let text = lines[i].to_owned()
    { ..cue, text, marks: [{ start_ms, text, }], }
  })
  let result : Project = { ..self, cues, }
  if result.safe_edit() {
    Ok(result)
  } else {
    Err("invalid")
  }
}

///|
/// Map internal mark edges from the source to the edited string. Edges
/// inside a match follow Unicode scalars, which may occupy one or two
/// UTF-16 units. Outside edges shift by the accumulated length delta.
fn replace_cue(
  cue : @timeline.Cue,
  needle : String,
  substitute : String,
  budget : Int32,
) -> Result[(@timeline.Cue, Int32), String] {
  let edges : Array[Int32] = []
  let mut offset = 0
  for mark in cue.marks {
    offset += mark.text.length()
    edges.push(offset)
  }
  let out = StringBuilder()
  let mut cursor = 0
  let mut delta = 0
  let mut next = 0
  let mut count = 0
  let growth = substitute.length() - needle.length()
  for i, chunk in cue.text.split(needle) {
    if i > 0 {
      guard growth <= budget - delta else { return Err("size") }
      let stop = cursor + needle.length()
      while next < edges.length() && edges[next] <= cursor {
        edges[next] += delta
        next += 1
      }
      if next < edges.length() && edges[next] < stop {
        let replacements = substitute.iter()
        let mut old = cursor
        let mut pos = cursor + delta
        for c in needle {
          guard replacements.next() is Some(replacement) else {
            return Err("boundary")
          }
          old += c.utf16_len()
          pos += replacement.utf16_len()
          if next < edges.length() && edges[next] == old {
            edges[next] = pos
            next += 1
          }
        }
        guard replacements.next() is None else { return Err("boundary") }
      }
      out.write_string(substitute)
      cursor = stop
      delta += growth
      count += 1
    }
    out.write_view(chunk)
    cursor += chunk.length()
  }
  let text = out.to_string()
  guard !text.trim(chars=" \t\r　\u{FEFF}").is_empty() else {
    return Err("boundary")
  }
  let marks : Array[@timeline.Mark] = []
  let mut from = 0
  for i, m in cue.marks {
    let until = if i < next { edges[i] } else { edges[i] + delta }
    guard until > from && until <= text.length() else { return Err("boundary") }
    let piece = text[from:until]
    if piece.trim(chars=" \t\r　\u{FEFF}").is_empty() &&
      !m.text.trim(chars=" \t\r　\u{FEFF}").is_empty() {
      return Err("boundary")
    }
    marks.push({ ..m, text: piece.to_owned(), })
    from = until
  }
  Ok(({ ..cue, text, marks, }, count))
}

///|
/// Literal, non-overlapping find/replace. Scope is all lyrics or one
/// zero-based row. No changes are returned if any match is unsafe.
pub fn Project::replace_text(
  self : Project,
  needle : String,
  substitute : String,
  row~ : Int32 = -1,
) -> Result[(Project, Int32), String] {
  guard needle.length() <= EDIT_LIMIT && substitute.length() <= EDIT_LIMIT else {
    return Err("size")
  }
  guard !needle.is_empty() &&
    !needle.contains_char('\n') &&
    !needle.contains_char('\r') &&
    !needle.contains_char('\u0000') else {
    return Err("empty")
  }
  guard row >= -1 &&
    row < self.cues.length() &&
    !substitute.contains_char('\n') &&
    !substitute.contains_char('\r') &&
    !substitute.contains_char('\u0000') else {
    return Err("invalid")
  }
  let mut budget = EDIT_LIMIT
  for cue in self.cues {
    guard cue.text.length() <= budget && cue.marks.length() <= budget / 14 else {
      return Err("size")
    }
    budget -= cue.text.length() + 15
    if !cue.marks.is_empty() {
      budget -= (cue.marks.length() + 1) * 14
    }
    guard budget >= 0 else { return Err("size") }
  }
  let cues = self.cues.copy()
  let mut count = 0
  for i, cue in self.cues {
    if (row >= 0 && i != row) || !cue.text.contains(needle) {
      continue
    }
    match replace_cue(cue, needle, substitute, budget) {
      Err(code) => return Err(code)
      Ok((updated, n)) => {
        budget -= updated.text.length() - cue.text.length()
        cues[i] = updated
        count += n
      }
    }
  }
  if count == 0 {
    return Ok((self, 0))
  }
  let result : Project = { ..self, cues, }
  if result.safe_edit() {
    Ok((result, count))
  } else {
    Err("invalid")
  }
}
