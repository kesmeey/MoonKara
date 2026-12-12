///|
/// Give sorted lines a display interval. Simultaneous lines remain separate
/// cues with the same end. The four-second cap keeps lyrics out of long rests.
/// An error identifies the first invalid start in milliseconds.
pub fn schedule(lines : Array[Line]) -> Result[Array[Cue], Int32] {
  let cues : Array[Cue] = []
  let mut i = 0
  while i < lines.length() {
    let start = lines[i].start_ms
    if start < 0 || start == @int.MAX_VALUE {
      return Err(start)
    }
    let mut next = i + 1
    while next < lines.length() && lines[next].start_ms == start {
      next += 1
    }
    let limit = start + (4000).min(@int.MAX_VALUE - start)
    let end = if next == lines.length() {
      limit
    } else {
      let next_start = lines[next].start_ms
      if next_start < start {
        return Err(next_start)
      }
      next_start.min(limit)
    }
    for k in i..<next {
      cues.push({
        start_ms: start,
        end_ms: end,
        text: lines[k].text,
        marks: [],
      })
    }
    i = next
  }
  Ok(cues)
}
