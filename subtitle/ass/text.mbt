///|
fn text_time(ms : Int32, web : Bool) -> String {
  let sep = if web { "." } else { "," }
  "\{two(ms / 3600000)}:\{two(ms / 60000 % 60)}:\{two(ms / 1000 % 60)}\{sep}\{(ms%1000).to_string().pad_start(3,'0')}"
}

///|
/// Keep each independently timed phrase, in stable playback order.
pub fn captions(tracks : Array[Track], web~ : Bool = false) -> String {
  let list : Array[(Int32, Int32, @timeline.Cue)] = []
  for t in tracks {
    for c in t.cues {
      list.push((c.start_ms, list.length(), c))
    }
  }
  list.sort_by((a, b) => {
    if a.0 == b.0 {
      a.1.compare(b.1)
    } else {
      a.0.compare(b.0)
    }
  })
  let result = StringBuilder()
  if web {
    result.write_string("WEBVTT\n\n")
  }
  for i, entry in list {
    let cue = entry.2
    let line = cue.text
      .replace_all(old="&", new="&amp;")
      .replace_all(old="<", new="&lt;")
      .replace_all(old=">", new="&gt;")
      .replace_all(old="\r", new=" ")
      .replace_all(old="\n", new=" ")
    result.write_string(
      "\{i+1}\n\{text_time(cue.start_ms,web)} --> \{text_time(cue.end_ms,web)}\n\{line}\n\n",
    )
  }
  result.to_string()
}
