///|
/// The in-memory project keeps file I/O outside the portable library.
pub struct Project {
  cues : Array[@timeline.Cue]
}

///|
pub(all) enum ImportError {
  InvalidLines(Array[@lrc.Issue])
  EmptyLyrics
  InvalidStart(Int32)
}

///|
/// Require a complete import. Use the LRC package directly for partial
/// results, for example to annotate individual lines in a text editor.
pub fn from_lrc(text : String) -> Result[Project, ImportError] {
  let doc = @lrc.parse(text)
  if !doc.issues.is_empty() {
    return Err(InvalidLines(doc.issues))
  }
  if doc.lines.is_empty() {
    return Err(EmptyLyrics)
  }
  match @timeline.schedule(doc.lines) {
    Ok(cues) => Ok({ cues, })
    Err(time) => Err(InvalidStart(time))
  }
}

///|
pub fn Project::to_ass(self : Project) -> String {
  @ass.render(self.cues)
}
