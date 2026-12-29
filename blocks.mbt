///|
/// Run independent recognition windows on both sides of each fixed phrase.
/// Every job uses the same immutable source and all jobs must succeed.
struct Blocks {
  jobs : Array[RealignPlan]
  mut current : Int32
}

///|
pub fn Project::plan_blocks(
  self : Project,
  first : Int32,
  last : Int32,
  start : Int32,
  end : Int32,
  duration : Int32,
  words : Map[String, String],
  singing~ : Bool = true,
  notes~ : @reading.Notes = @reading.empty_notes(),
) -> Result[Blocks, RealignError] {
  guard first >= 0 && first <= last && last < self.cues.length() else {
    return Err(Range("invalid_rows"))
  }
  guard start >= 0 && start < end && end <= duration && end - start <= 600000 else {
    return Err(Range("invalid_window"))
  }
  let jobs = []
  let mut i = first
  let mut a = start
  for j in first..<=last {
    let fixed = notes.locked.contains(j)
    let stop = self.stops.get(j)
    if !fixed && stop is None && j < last {
      continue
    }
    let until = if fixed { j - 1 } else { j }
    if i <= until {
      let b = if fixed {
        self.cues[j].start_ms.min(end)
      } else {
        stop.unwrap_or(end).min(end)
      }
      match
        self.plan_realign(i, until, a, b, duration, words, singing~, notes~) {
        Ok(plan) => jobs.push(plan)
        Err(error) => return Err(error)
      }
    }
    i = j + 1
    a = start.max(stop.unwrap_or(self.cues[j].end_ms))
    // A release marker can precede a long instrumental. Do not let
    // intervening notes consume the start of the following verse.
    if stop is Some(_) && i <= last {
      a = a.max(self.cues[i].start_ms)
    }
  }
  if jobs.is_empty() {
    return Err(Range("locked"))
  }
  Ok({ jobs, current: 0, })
}

///|
pub fn Blocks::next_window(self : Blocks) -> PlainWindow? {
  while self.current < self.jobs.length() {
    if self.jobs[self.current].next_window() is Some(window) {
      return Some(window)
    }
    self.current += 1
  }
  None
}

///|
pub fn Blocks::push_window(
  self : Blocks,
  values : FixedArray[Float]?,
) -> Result[Unit, PlainError] {
  guard self.jobs.get(self.current) is Some(job) else {
    return Err(InvalidFrames)
  }
  job.push_window(values)
}

///|
pub fn Blocks::weak_marks(self : Blocks) -> Array[(Int32, Int32)] {
  let items = []
  for job in self.jobs {
    items.append(job.weak_marks())
  }
  items
}

///|
pub fn Blocks::finish(self : Blocks) -> Result[Project, RealignError] {
  let cues = self.jobs[0].source.cues.copy()
  for job in self.jobs {
    match job.finish() {
      Err(e) => return Err(e)
      Ok(result) =>
        for i in job.first..<=job.last {
          cues[i] = result.cues[i]
        }
    }
  }
  Ok({ ..self.jobs[0].source, cues, })
}
