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
/// NextFire uses 1..26 for a..z. Preserve the segment boundaries used by
/// the editor even when a long mark or a small tsu is its own segment.
fn append_latin(ids : Array[Int32], kana : String, next : String) -> Bool {
  let spelling = @reading.romaji(kana)
  if kana == "ー" {
    guard ids.last() is Some(vowel) && vowel is (1 | 5 | 9 | 15 | 21) else {
      return false
    }
    ids.push(vowel)
    return true
  }
  let doubled = kana.has_suffix("っ")
  let stem = if doubled {
    spelling.strip_suffix("tsu").unwrap().to_owned()
  } else {
    spelling
  }
  for c in stem {
    if c == '\'' {
      // The apostrophe in n'a is a typographical separator.
      continue
    }
    guard c is ('a'..<='z') else { return false }
    ids.push(c.to_int() - 'a'.to_int() + 1)
  }
  if doubled {
    guard @reading.romaji(next).get_char(0) is Some(c) &&
      c is ('a'..<='z') &&
      !"aeioun".contains_char(c) else {
      return false
    }
    ids.push(if c == 'c' { 20 } else { c.to_int() - 'a'.to_int() + 1 })
  }
  true
}

///|
fn latin_id(c : Char) -> Int32? {
  match c {
    'a'..<='z' => Some(c.to_int() - 'a'.to_int() + 1)
    'A'..<='Z' => Some(c.to_int() - 'A'.to_int() + 1)
    'Ａ'..<='Ｚ' => Some(c.to_int() - 'Ａ'.to_int() + 1)
    'ａ'..<='ｚ' => Some(c.to_int() - 'ａ'.to_int() + 1)
    _ => None
  }
}

///|
fn phrase(
  text : String,
  words : Map[String, String],
  singing : Bool,
  pins~ : Array[@reading.Pin] = [],
  unresolved~ : Array[Int32]? = None,
) -> Result[Phrase, String] {
  let ids = []
  let pieces = []
  let offsets = []
  let mut prefix = ""
  let segments = @reading.analyze(text, words, pins~)
  for i, s in segments {
    // Only the version locator may search from the readable portions.
    // Keep unresolved text in its neighbouring display unit. Never assign
    // it a guessed pronunciation or apply this to ordinary alignment.
    if unresolved is Some(indices) &&
      (
        s.unknown ||
        (
          s.kana.is_empty() &&
          s.text.iter().any(c => c is ('0'..<='9' | '０'..<='９'))
        )
      ) {
      indices.push((pieces.length() - 1).max(0))
      if pieces.is_empty() {
        prefix += s.text
      } else {
        pieces[pieces.length() - 1] += s.text
      }
      continue
    }
    if s.unknown {
      return Err("unknown_word")
    }
    if s.kana.is_empty() {
      // The singing model already has a Latin alphabet. Give each word
      // a single displayed interval, with punctuation preserved verbatim.
      if singing && s.text.iter().any(c => latin_id(c) is Some(_)) {
        let body = s.text.trim_start(chars=" \t　")
        let gap = s.text[:s.text.length() - body.length()].to_owned()
        if pieces.is_empty() {
          prefix += gap
        } else {
          pieces[pieces.length() - 1] += gap
        }
        for token in @units.split(body.to_owned()) {
          let start = ids.length()
          for c in token {
            match latin_id(c) {
              Some(id) => ids.push(id)
              None if c.is_whitespace() ||
                c.is_ascii_punctuation() ||
                "’、。！？「」『』【】・…〜～（）♪♫，：　".contains_char(
                  c,
                ) => ()
              None => return Err("unknown_word")
            }
          }
          if start < ids.length() {
            offsets.push(start)
            pieces.push(prefix + token)
            prefix = ""
          } else if pieces.is_empty() {
            prefix += token
          } else {
            pieces[pieces.length() - 1] += token
          }
        }
        continue
      }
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
    if singing {
      let next = if i + 1 < segments.length() {
        segments[i + 1].kana
      } else {
        ""
      }
      guard append_latin(ids, s.kana, next) else { return Err("unknown_word") }
      continue
    }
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
  offset~ : Int32 = 0,
) -> Bool {
  target_hits(scores, ids, spans, offset, 0, ids.length()) * 3 >= ids.length()
}

///|
/// Both voices use a 20 ms stride. NextFire emits word delimiters (0)
/// as well as CTC blank (29). Either can be a gap on a Viterbi path.
fn emission(
  logits : FixedArray[Float],
  frame : Int32,
  width : Int32,
) -> Array[Double] {
  let row = Array::makei(width, j => logits[frame * width + j].to_double())
  if width == 32 && row[29] > row[0] {
    row[0] = row[29]
  }
  row
}

///|
/// Use the next distinct LRC anchor instead of the display-time cap.
/// Bound CPU and memory on long instrumental breaks. The WAV reader clips
/// the selected interval to the actual end of the recording.
pub fn Project::window_end(self : Project, row : Int32) -> Int32? {
  guard row >= 0 && row < self.cues.length() else { return None }
  let start = self.cues[row].start_ms
  let cap = start + (12000).min(@int.MAX_VALUE - start)
  let limit = cap.min(self.stops.get(row).unwrap_or(cap))
  for i in (row + 1)..<self.cues.length() {
    let next = self.cues[i].start_ms
    if next > start {
      return Some(next.min(limit))
    }
  }
  Some(limit)
}

///|
/// Align Kaiwa or NextFire logits to a single unmarked line. The wav2vec2 convolution
/// stack covers 400 samples and advances by 320 samples at 16 kHz.
/// Reject unsupported alignments rather than replacing user timings.
pub fn Project::align_kana(
  self : Project,
  row : Int32,
  sample_count : Int32,
  logits : FixedArray[Float],
  words : Map[String, String],
  singing~ : Bool = false,
) -> Result[Project, String] {
  match self.align_kana_report(row, sample_count, logits, words, singing~) {
    Ok((song, _)) => Ok(song)
    Err(code) => Err(code)
  }
}

///|
/// As align_kana, also returning zero-based unit indices to review.
pub fn Project::align_kana_report(
  self : Project,
  row : Int32,
  sample_count : Int32,
  logits : FixedArray[Float],
  words : Map[String, String],
  singing~ : Bool = false,
  pins~ : Array[@reading.Pin] = [],
  retry_estimate~ : Bool = false,
) -> Result[(Project, Array[Int32]), String] {
  match
    self.solve_row(
      row, sample_count, logits, words, singing, pins, retry_estimate,
    ) {
    Err(reason) => Err(reason)
    Ok(result) => {
      let cues = self.cues.copy()
      cues[row] = result.cue
      Ok(({ ..self, cues, }, result.weak))
    }
  }
}

///|
/// Kept only during a single call. Live scoring needs the same Viterbi
/// evidence as the ordinary editor, including the original model frames.
priv struct RowSolution {
  cue : @timeline.Cue
  weak : Array[Int32]
  scores : Array[Array[Double]]
  ids : Array[Int32]
  spans : Array[@ctc.Span]
}

///|
fn Project::solve_row(
  self : Project,
  row : Int32,
  sample_count : Int32,
  logits : FixedArray[Float],
  words : Map[String, String],
  singing : Bool,
  pins : Array[@reading.Pin],
  allow_timed : Bool,
) -> Result[RowSolution, String] {
  guard self.window_end(row) is Some(end) else { return Err("invalid_row") }
  let cue = self.cues[row]
  guard cue.marks.is_empty() || allow_timed else { return Err("already_timed") }
  let plan = match phrase(cue.text, words, singing, pins~) {
    Ok(p) => p
    Err(err) => return Err(err)
  }
  guard sample_count >= 400 && sample_count <= (end - cue.start_ms) * 16 else {
    return Err("invalid_samples")
  }
  let frames = (sample_count - 400) / 320 + 1
  let width = if singing { 32 } else { 85 }
  guard logits.length() == frames * width else { return Err("invalid_scores") }
  let rows = Array::makei(frames, i => emission(logits, i, width))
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
  let weak = weak_units(rows, plan.ids, spans, plan.offsets)
  guard fit_marks(marks, cue.start_ms, end_ms, weak) else {
    return Err("weak_audio")
  }
  Ok({
    cue: { ..cue, marks, end_ms, },
    weak,
    scores: rows,
    ids: plan.ids,
    spans,
  })
}
