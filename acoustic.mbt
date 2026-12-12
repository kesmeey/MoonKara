///|
/// The fixed Kaiwa kana head has 3 special symbols, 82 kana and blank ID 0.
/// Measured against the pinned model's vocab.json, including small kana.
let symbols : Array[Char] = "ぁあぃいぅうぇえぉおかがきぎくぐけげこごさざしじすずせぜそぞただちぢっつづてでとどなにぬねのはばぱひびぴふぶぷへべぺほぼぽまみむめもゃやゅゆょよらりるれろわをんゔー".to_array()

///|
/// Preserve each orthographic compound as one displayed unit when there is
/// no defensible one-to-one mapping from its kana to the individual kanji.
priv struct Phrase {
  ids : Array[Int32]
  offsets : Array[Int32]
  pieces : Array[String]
}

///|
fn phrase(text : String, words : Map[String, String]) -> Result[Phrase, String] {
  let ids = []
  let pieces = []
  let offsets = []
  let mut prefix = ""
  for s in @reading.analyze(text, words) {
    if s.unknown {
      return Err("unknown_word")
    }
    if s.kana.is_empty() {
      for c in s.text {
        if !(c.is_whitespace() ||
          c.is_ascii_punctuation() ||
          "、。！？「」『』【】・…〜～（）♪♫，：　".contains_char(
            c,
          )) {
          return Err("unknown_word")
        }
      }
      if pieces.is_empty() {
        prefix += s.text
      } else {
        pieces[pieces.length() - 1] += s.text
      }
      continue
    }
    offsets.push(ids.length())
    pieces.push(prefix + s.text)
    prefix = ""
    for c in s.kana {
      guard symbols.search(c) is Some(id) else { return Err("unknown_word") }
      ids.push(id + 3)
    }
  }
  guard !ids.is_empty() else { return Err("unknown_word") }
  Ok({ ids, offsets, pieces, })
}

///|
/// A forced path always exists for sufficiently long audio, even when the
/// words are wrong. Count targets supported by a winning non-blank frame.
fn supported(
  scores : Array[Array[Double]],
  ids : Array[Int32],
  spans : Array[@ctc.Span],
) -> Bool {
  let mut hits = 0
  for i, span in spans {
    for f in span.start_frame..<span.end_frame {
      let label = scores[f][ids[i]]
      if label > scores[f][0] && scores[f].all(v => v <= label) {
        hits += 1
        break
      }
    }
  }
  hits * 3 >= ids.length()
}

///|
/// Use the next distinct LRC anchor instead of the display-time cap.
/// Bound CPU and memory on long instrumental breaks. The WAV reader clips
/// the selected interval to the actual end of the recording.
pub fn Project::window_end(self : Project, row : Int32) -> Int32? {
  guard row >= 0 && row < self.cues.length() else { return None }
  let start = self.cues[row].start_ms
  let limit = start + (12000).min(@int.MAX_VALUE - start)
  for i in (row + 1)..<self.cues.length() {
    let next = self.cues[i].start_ms
    if next > start {
      return Some(next.min(limit))
    }
  }
  Some(limit)
}

///|
/// Map Kaiwa logits to a single unmarked line. The wav2vec2 convolution
/// stack covers 400 samples and advances by 320 samples at 16 kHz.
/// Reject unsupported alignments rather than replacing user timings.
pub fn Project::align_kana(
  self : Project,
  row : Int32,
  sample_count : Int32,
  logits : FixedArray[Float],
  words : Map[String, String],
) -> Result[Project, String] {
  guard self.window_end(row) is Some(end) else { return Err("invalid_row") }
  let cue = self.cues[row]
  guard cue.marks.is_empty() else { return Err("already_timed") }
  let plan = match phrase(cue.text, words) {
    Ok(p) => p
    Err(err) => return Err(err)
  }
  guard sample_count >= 400 && sample_count <= (end - cue.start_ms) * 16 else {
    return Err("invalid_samples")
  }
  let frames = (sample_count - 400) / 320 + 1
  guard logits.length() == frames * 85 else { return Err("invalid_scores") }
  let rows = Array::makei(frames, i => {
    Array::makei(85, j => logits[i * 85 + j].to_double())
  })
  let spans = match @ctc.align(rows, plan.ids, 0) {
    Ok(path) => path
    Err(code) => return Err(code)
  }
  guard supported(rows, plan.ids, spans) else { return Err("weak_audio") }
  let marks : Array[@timeline.Mark] = plan.pieces.mapi((i, text) => {
    let span = spans[plan.offsets[i]]
    { start_ms: cue.start_ms + span.start_frame * 20 + 12, text, }
  })
  // Keep a short audible tail after the last CTC peak. Never cross the
  // recording or lyric window, even for a final partially filled frame.
  let tail = spans[spans.length() - 1].end_frame * 20 + 100
  let end_ms = cue.start_ms + tail.min(sample_count / 16)
  let cues = self.cues.copy()
  cues[row] = { ..cue, marks, end_ms, }
  Ok({ cues, })
}
