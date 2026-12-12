///|
/// Zero-based row and displayed unit. Line-only findings point at unit 0.
/// at_ms is the seek position. duration_ms measures the flagged extent.
pub(all) struct ReviewIssue {
  row : Int32
  unit : Int32
  code : String
  at_ms : Int32
  duration_ms : Int32
}

///|
/// Call only after CTC has validated the emission matrix and found a path.
/// A winning non-blank frame counts once, regardless of the target's length.
fn target_hits(
  scores : Array[Array[Double]],
  ids : Array[Int32],
  spans : Array[@ctc.Span],
  offset : Int32,
  first : Int32,
  stop : Int32,
) -> Int32 {
  let mut hits = 0
  for i in first..<stop {
    let span = spans[offset + i]
    for f in span.start_frame..<span.end_frame {
      let row = scores[f]
      let label = row[ids[i]]
      if label > row[0] && row.all(v => v <= label) {
        hits += 1
        break
      }
    }
  }
  hits
}

///|
/// Group emissions by displayed unit, not by Unicode character. A compound
/// may map to several kana or Latin targets. The line-level acceptance
/// threshold is separate: flag a unit with fewer than half of its targets
/// supported, without changing or rejecting the alignment.
fn weak_units(
  scores : Array[Array[Double]],
  ids : Array[Int32],
  spans : Array[@ctc.Span],
  offsets : Array[Int32],
  base~ : Int32 = 0,
) -> Array[Int32] {
  let weak = []
  for unit, first in offsets {
    let stop = offsets.get(unit + 1).unwrap_or(ids.length())
    let hits = target_hits(scores, ids, spans, base, first, stop)
    if 2 * hits < stop - first {
      weak.push(unit)
    }
  }
  weak
}

///|
/// 10 ms RMS bins. Use the strongest pair near this unit rather than a
/// whole-track peak: a distant chorus or a single click must not suppress
/// a quiet verse. Cap the gate so a loud adjacent word has limited influence.
fn review_activity(
  energy : Array[Double],
  start : Int32,
  end : Int32,
) -> (Int32, Int32)? {
  // Only count complete bins inside the marked interval.
  let first = start / 10 + (if start % 10 == 0 { 0 } else { 1 })
  let stop = end / 10
  let mut onset = -1
  let mut after = 0
  // Re-estimate the gate every 100 ms. Even on a sustained note a loud
  // ending should not erase the quiet beginning several seconds earlier.
  for block = first; block + 1 < stop; block = block + 10 {
    let lo = (block - 50).max(0)
    let hi = (block + 60).min(energy.length())
    let mut reference = 0.0
    for i in (lo + 1)..<hi {
      reference = reference.max(energy[i - 1].min(energy[i]))
    }
    let threshold = (reference * 0.015).max(0.00008).min(0.002)
    for i in (block + 1)..<(block + 11).min(stop) {
      if energy[i - 1] >= threshold && energy[i] >= threshold {
        if onset < 0 {
          onset = (i - 1) * 10
        }
        after = (i + 1) * 10
      }
    }
  }
  if onset < 0 {
    None
  } else {
    Some((onset, after))
  }
}

///|
/// Review existing timestamps without changing any project data. Untimed
/// lines have a default display end, which is not a measured vocal release.
/// Report a region crossing the audio end once per line, at the first
/// unit affected. Discard inconsistent envelopes, retaining timing checks.
pub fn Project::review(
  self : Project,
  audio : @audio.Envelope?,
) -> Array[ReviewIssue] {
  let sound = match audio {
    Some(a) if a.duration_ms > 0 &&
      a.energy.length() == (a.duration_ms - 1) / 10 + 1 &&
      a.energy.all(v => v >= 0.0 && v <= 1.0) => Some(a)
    _ => None
  }
  let issues : Array[ReviewIssue] = []
  let mut group_start = -1
  let mut group_end = 0
  let mut earlier_end = 0
  for row, cue in self.cues {
    // Simultaneous rows (e.g. a duet or translation) are allowed. The
    // longest prior line matters even if a shorter row intervenes.
    if group_start != cue.start_ms {
      earlier_end = earlier_end.max(group_end)
      group_start = cue.start_ms
      group_end = 0
    }
    group_end = group_end.max(cue.end_ms)
    let onset = if cue.marks.is_empty() {
      cue.start_ms
    } else {
      cue.marks[0].start_ms
    }
    if onset < earlier_end {
      issues.push({
        row,
        unit: 0,
        code: "overlap",
        at_ms: onset,
        duration_ms: earlier_end.min(cue.end_ms) - onset,
      })
    }
    if cue.marks.is_empty() {
      let outside = sound is Some(a) && onset >= a.duration_ms
      issues.push({
        row,
        unit: 0,
        code: if outside {
          "outside"
        } else {
          "untimed"
        },
        at_ms: onset,
        duration_ms: cue.end_ms - onset,
      })
      continue
    }
    let mut overrun = false
    for unit, mark in cue.marks {
      let at_ms = mark.start_ms
      let stop = cue.unit_end(unit)
      let duration_ms = stop - at_ms
      if duration_ms < MIN_DRAG_MS {
        issues.push({ row, unit, code: "short", at_ms, duration_ms, })
      }
      guard sound is Some(a) else { continue }
      if stop > a.duration_ms {
        if !overrun {
          issues.push({
            row,
            unit,
            code: "outside",
            at_ms,
            duration_ms: cue.end_ms - at_ms.max(a.duration_ms),
          })
          overrun = true
        }
        continue
      }
      if duration_ms < 180 {
        continue
      }
      guard review_activity(a.energy, at_ms, stop) is Some((first, last)) else {
        issues.push({ row, unit, code: "silent", at_ms, duration_ms, })
        continue
      }
      if first - at_ms >= 220 {
        issues.push({
          row,
          unit,
          code: "late_start",
          at_ms,
          duration_ms: first - at_ms,
        })
      }
      // A rest before another word on the same line belongs to the
      // preceding mark by definition; only flag an adjustable final end.
      if unit + 1 == cue.marks.length() && stop - last >= 500 {
        issues.push({
          row,
          unit,
          code: "silent_tail",
          at_ms,
          duration_ms: stop - last,
        })
      }
    }
  }
  issues
}
