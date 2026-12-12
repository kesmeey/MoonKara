///|
/// A line from the input, before display durations have been decided.
pub(all) struct Line {
  start_ms : Int32
  text : String
}

///|
/// One sung unit. Its end is the next mark or the end of the cue.
pub(all) struct Mark {
  start_ms : Int32
  text : String
}

///|
/// A caption shown on the half-open interval [start_ms, end_ms).
/// Empty marks preserve the original line without fabricating timing.
pub(all) struct Cue {
  start_ms : Int32
  end_ms : Int32
  text : String
  marks : Array[Mark]
}

///|
pub fn Cue::unit_end(self : Cue, i : Int32) -> Int32 {
  if i + 1 < self.marks.length() {
    self.marks[i + 1].start_ms
  } else {
    self.end_ms
  }
}
