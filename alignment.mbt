///|
/// Counts describe lines. Previously timed lines retain their original marks.
pub struct Draft {
  project : Project
  estimated : Int32
  kept : Int32
  skipped : Int32
}

///|
/// Create a separate draft from activity inside each line's time window.
/// Preserve the original line start so a new first mark can follow a rest.
pub fn Project::draft(
  self : Project,
  audio : @audio.Envelope,
  rows? : Array[Int32],
) -> Draft {
  let mut estimated = 0
  let mut kept = 0
  let mut skipped = 0
  let cues = self.cues.mapi((i, cue) => {
    if rows is Some(only) && !only.contains(i) {
      return cue
    }
    if !cue.marks.is_empty() {
      kept += 1
      return cue
    }
    let units = @units.split(cue.text)
    guard @audio.estimate(audio, cue.start_ms, cue.end_ms, units.length())
      is Some(cuts) else {
      skipped += 1
      return cue
    }
    let marks : Array[@timeline.Mark] = units.mapi((i, text) => {
      start_ms: cuts[i],
      text,
    })
    estimated += 1
    { ..cue, end_ms: cuts[units.length()], marks, }
  })
  { project: { ..self, cues, }, estimated, kept, skipped, }
}
