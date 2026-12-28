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
  for lock in notes.locked {
    if lock < first || lock > last {
      continue
    }
    if i < lock {
      let a = if i == first {
        start
      } else {
        self.cues[i - 1].end_ms.max(start)
      }
      let b = self.cues[lock].start_ms.min(end)
      match
        self.plan_realign(i, lock - 1, a, b, duration, words, singing~, notes~) {
        Ok(plan) => jobs.push(plan)
        Err(error) => return Err(error)
      }
    }
    i = lock + 1
  }
  if i <= last {
    let a = if i == first { start } else { self.cues[i - 1].end_ms.max(start) }
    match
      self.plan_realign(i, last, a, end, duration, words, singing~, notes~) {
      Ok(plan) => jobs.push(plan)
      Err(error) => return Err(error)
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
  Ok({ cues, })
}
