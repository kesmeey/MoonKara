///|
/// A line from the input, before display durations have been decided.
pub(all) struct Line {
  start_ms : Int32
  text : String
}

///|
/// A caption shown on the half-open interval [start_ms, end_ms).
pub(all) struct Cue {
  start_ms : Int32
  end_ms : Int32
  text : String
}
