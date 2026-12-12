///|
priv struct EdgeDrag {
  index : Int32
  initial_ms : Int32
  lo : Int32
  hi : Int32
  mut at : Int32
}

///|
priv struct TimingEditor {
  mut looping : Bool
  mut first_ms : Int32
  mut last_ms : Int32
  mut drag : EdgeDrag?
  mut plain_line : (Int32, @timeline.Cue)?
  mut pieces : Array[String]
  taps : Array[Int32]
}

///|
fn timeline_state() -> TimingEditor {
  {
    looping: false,
    first_ms: 0,
    last_ms: 1,
    drag: None,
    plain_line: None,
    pieces: [],
    taps: [],
  }
}

///|
/// Bind events to the stable parent because an edit replaces all the handles.
extern "js" fn bind_track(
  start : (Int32) -> Unit,
  drag : (Double) -> Unit,
  finish : (Bool) -> Unit,
  seek : (Double) -> Unit,
  nudge : (Int32, Int32) -> Unit,
  tap : () -> Unit,
) -> Unit =
  #| (start, move, finish, seek, nudge, tap) => {
  #|   const track = document.getElementById("tlTrack");
  #|   let active = null;
  #|   let suppressClick = false;
  #|   const end = commit => {
  #|     if (!active) return;
  #|     const {id, node} = active;
  #|     active = null;
  #|     node.classList.remove("dragging");
  #|     if (track.hasPointerCapture(id)) track.releasePointerCapture(id);
  #|     finish(commit);
  #|   };
  #|   track.onpointerdown = e => {
  #|     if (e.button !== 0 || active) return;
  #|     let node = e.target.closest("[data-edge]");
  #|     suppressClick = !!node;
  #|     if (!node) return;
  #|     // Adjacent touch targets can overlap. Pick the nearest actual line.
  #|     const distance = el => {
  #|       const box = el.getBoundingClientRect();
  #|       return Math.abs(e.clientX-(box.left+box.right)/2);
  #|     };
  #|     for (const el of document.elementsFromPoint(e.clientX,e.clientY)) {
  #|       if (el.matches("[data-edge]") && distance(el)<distance(node)) node = el;
  #|     }
  #|     e.preventDefault();
  #|     node.focus({preventScroll:true});
  #|     active = {id:e.pointerId, node, x:e.clientX, width:track.clientWidth};
  #|     track.setPointerCapture(e.pointerId);
  #|     node.classList.add("dragging");
  #|     start(Number(node.dataset.edge));
  #|   };
  #|   track.onpointermove = e => {
  #|     if (active?.id === e.pointerId) move((e.clientX-active.x)/active.width);
  #|   };
  #|   track.onpointerup = e => {
  #|     if (active?.id !== e.pointerId) return;
  #|     move((e.clientX-active.x)/active.width);
  #|     end(true);
  #|   };
  #|   track.onpointercancel = track.onlostpointercapture = e => {
  #|     if (active?.id === e.pointerId) end(false);
  #|   };
  #|   // Ignore the synthetic click delivered to the capture target after dragging.
  #|   track.onclick = e => {
  #|     if (e.target.closest("[data-edge]") || suppressClick) {
  #|       suppressClick = false;
  #|       return;
  #|     }
  #|     seek((e.clientX-track.getBoundingClientRect().left-track.clientLeft)/track.clientWidth);
  #|   };
  #|   track.onkeydown = e => {
  #|     if (active || !e.target.matches("[data-edge]")) return;
  #|     if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
  #|     e.preventDefault();
  #|     const i = Number(e.target.dataset.edge);
  #|     nudge(i, (e.key === "ArrowLeft" ? -1 : 1)*(e.shiftKey ? 1 : 10));
  #|     document.getElementById("tlEdge"+i)?.focus({preventScroll:true});
  #|   };
  #|   window.addEventListener("keydown", e => {
  #|     if (e.key === "Escape" && active) { end(false); return; }
  #|     if (e.code !== "KeyT" || active || e.repeat || e.altKey || e.metaKey || e.ctrlKey
  #|         || e.target.matches("input:not([type=range]),select,textarea,[contenteditable]")
  #|         || document.querySelector("dialog[open]")) return;
  #|     tap();
  #|   });
  #| }

///|
extern "js" fn set_handle(index : Int32, pct : Double) -> Unit =
  #| (i,p) => {
  #|   const get = id => document.getElementById(id);
  #|   get("tlEdge"+i).style.left = p+"%";
  #|   const prev = get("tlBand"+(i-1)), next = get("tlBand"+i);
  #|   if (prev) prev.style.right = (100-p)+"%";
  #|   if (next) next.style.left = p+"%";
  #| }

///|
extern "js" fn place_cursor(pct : Double) -> Unit =
  #| p => {
  #|   const line = document.getElementById("tlCursor");
  #|   line.hidden = p<0 || p>100;
  #|   if (!line.hidden) line.style.left=p+"%";
  #| }

///|
extern "js" fn paint_peaks(bins : FixedArray[Double]) -> Unit =
  #| bins => {
  #|   const graph = document.getElementById("tlWave");
  #|   graph.width = bins.length*3;
  #|   graph.height = 110;
  #|   const ctx = graph.getContext("2d");
  #|   ctx.fillStyle = "#c9bbff";
  #|   bins.forEach((v,i) => ctx.fillRect(3*i,55-v*53,2.3,v*106));
  #| }

///|
fn TimingEditor::width(self : TimingEditor) -> Int32 {
  self.last_ms - self.first_ms
}

///|
fn TimingEditor::pct(self : TimingEditor, ms : Int32) -> Double {
  100.0 * (ms - self.first_ms).to_double() / self.width().to_double()
}

///|
fn TimingEditor::time(self : TimingEditor, fraction : Double) -> Int32 {
  self.first_ms +
  (fraction.max(0.0).min(1.0) * self.width().to_double()).round().to_int()
}

///|
fn Studio::cursor(self : Studio) -> Unit {
  place_cursor(self.timing.pct(self.view.ms))
}

///|
fn Studio::timeline_labels(self : Studio) -> Unit {
  let l = self.locale
  text("tlLoopLabel", l.pick("单行循环", "行をループ", "Loop line"))
  text("tlClear", l.pick("清除打点", "リセット", "Clear taps"))
  title(
    "tlTrack",
    l.pick("当前行时间轴", "行のタイムライン", "Line timeline"),
  )
  attr(
    "tlPunch",
    "title",
    l.pick(
      "在播放头位置记录下一个单元的开始时间（T）", "再生位置を次の開始時刻に設定（T）",
      "Mark the next onset at the playhead (T)",
    ),
  )
}

///|
/// The display includes a little context on either side of the cue. No
/// samples are synthesized for silent preview or past the end of the WAV.
fn Studio::plot_wave(self : Studio) -> Unit {
  let t = self.timing
  guard self.wav is Some(audio) else {
    hide("tlWave", true)
    return
  }
  let first = t.first_ms / 10
  let count = (t.last_ms - 1) / 10 + 1 - first
  let stop = (first + count).min(audio.energy.length())
  if stop <= first {
    hide("tlWave", true)
    return
  }
  let n = count.min(900)
  let bins = FixedArray::make(n, 0.0)
  let mut peak = 0.001
  for k in first..<stop {
    let i = ((k - first).to_double() * n.to_double() / count.to_double()).to_int()
    bins[i] = bins[i].max(audio.energy[k])
    peak = peak.max(bins[i])
  }
  hide("tlWave", false)
  paint_peaks(bins.map(h => h / peak))
}

///|
fn Studio::blocks(self : Studio) -> Unit {
  let t = self.timing
  let l = self.locale
  let v = self.view
  let cue = v.song.cues[v.row]
  let plain = cue.marks.is_empty()
  let out = StringBuilder()
  hide("tlPunch", !plain)
  hide("tlClear", t.taps.is_empty())
  text("tlValue", "")
  if plain {
    text(
      "tlHelp",
      l.pick(
        "播放时按 T，依次记录每个单元的起点。", "再生中に T キーで順に開始時刻を記録。",
        "Press T at the start of each unit during playback.",
      ),
    )
    let next = t.taps.length()
    let piece = t.pieces[next]
    let label = l.pick("打点", "記録", "Tap")
    text("tlPunch", "\{label} · \{piece}  \{next+1}/\{t.pieces.length()}")
    let x = t.pct(cue.start_ms)
    let y = 100.0 - t.pct(cue.end_ms)
    out.write_string(
      "<div class=\"tlBand\" style=\"left:\{x}%;right:\{y}%\"><span>\{escape_text(cue.text)}</span></div>",
    )
    for at in t.taps {
      out.write_string(
        "<span class=\"tlEdge recorded\" style=\"left:\{t.pct(at)}%\"></span>",
      )
    }
  } else {
    text(
      "tlHelp",
      l.pick(
        "拖动分界线调整时间，点击轨道定位。", "境界をドラッグして調整。クリックで移動。",
        "Drag a boundary to adjust timing. Click the track to seek.",
      ),
    )
    for i, m in cue.marks {
      let x = t.pct(m.start_ms)
      let y = 100.0 - t.pct(cue.unit_end(i))
      let selected = if i == v.unit { " isSelected" } else { "" }
      out.write_string(
        "<div id=\"tlBand\{i}\" class=\"tlBand\{selected}\" style=\"left:\{x}%;right:\{y}%\"><span>\{escape_text(m.text)}</span></div>",
      )
    }
    let label = l.pick(
      "分界线（毫秒）", "境界（ミリ秒）", "Boundary (ms)",
    )
    for i in 0..<=cue.marks.length() {
      let at = if i == cue.marks.length() {
        cue.end_ms
      } else {
        cue.marks[i].start_ms
      }
      guard v.song.edge_range(v.row, i) is Some((lo, hi)) else { continue }
      out.write_string(
        "<span id=\"tlEdge\{i}\" class=\"tlEdge\" data-edge=\"\{i}\" role=\"slider\" tabindex=\"0\" aria-label=\"\{label} \{i+1}\" aria-valuemin=\"\{lo}\" aria-valuemax=\"\{hi.min(t.last_ms)}\" aria-valuenow=\"\{at}\" title=\"\{clock(at)}\" style=\"left:\{t.pct(at)}%\"></span>",
      )
    }
  }
  markup("tlBlocks", out.to_string())
}

///|
fn Studio::draw_timeline(self : Studio) -> Unit {
  let t = self.timing
  let cue = self.view.song.cues[self.view.row]
  t.drag = None
  // Preserve unfinished work when changing the UI language or attaching a WAV.
  if cue.marks.is_empty() {
    if !(t.plain_line is Some((row, prior)) &&
      row == self.view.row &&
      cue.start_ms == prior.start_ms &&
      cue.end_ms == prior.end_ms &&
      cue.text == prior.text) {
      t.taps.clear()
      t.pieces = @units.split(cue.text)
      t.plain_line = Some((self.view.row, cue))
    }
  } else {
    t.plain_line = None
    t.taps.clear()
    t.pieces = []
  }
  let pad = ((cue.end_ms - cue.start_ms) / 12).max(20).min(500)
  t.first_ms = (cue.start_ms - pad).max(0)
  t.last_ms = cue.end_ms + (2147483647 - cue.end_ms).min(pad)
  let out = StringBuilder()
  for i in 0..<=8 {
    let f = i.to_double() / 8.0
    out.write_string(
      "<span style=\"left:\{f*100.0}%\"><b>\{clock(t.time(f))}</b></span>",
    )
  }
  markup("tlScale", out.to_string())
  self.plot_wave()
  self.blocks()
  self.cursor()
  let valid = cue.end_ms.min(self.duration) - cue.start_ms >=
    @moonkara.MIN_DRAG_MS
  disable("loopLine", !valid)
  if !valid {
    t.looping = false
  }
  attr("loopLine", "aria-pressed", t.looping.to_string())
}

///|
fn Studio::prepare_loop(self : Studio) -> Unit {
  if self.timing.looping {
    let cue = self.view.song.cues[self.view.row]
    if self.view.ms < cue.start_ms ||
      self.view.ms >= cue.end_ms.min(self.duration) {
      self.position(cue.start_ms, follow=false)
    }
  }
}

///|
fn Studio::repeat_line(self : Studio, ms : Int32) -> Bool {
  guard self.timing.looping && self.playing else { return false }
  let cue = self.view.song.cues[self.view.row]
  guard ms >= cue.end_ms.min(self.duration) else { return false }
  self.seek(cue.start_ms, follow=false)
  true
}

///|
fn Studio::jump_on_track(self : Studio, fraction : Double) -> Unit {
  let t = self.timing
  let v = self.view
  let cue = v.song.cues[v.row]
  let ms = t.time(fraction)
  if !cue.marks.is_empty() {
    let index = (cue.marks.count_if(m => m.start_ms <= ms) - 1).max(0)
    if index != v.unit {
      self.view = { ..v, unit: index, }
      self.display_times()
    }
  }
  self.seek(ms, follow=false)
}

///|
fn Studio::grab_edge(self : Studio, index : Int32) -> Unit {
  let v = self.view
  let cue = v.song.cues[v.row]
  guard v.song.edge_range(v.row, index) is Some((lo, hi)) else { return }
  let initial_ms = if index == cue.marks.length() {
    cue.end_ms
  } else {
    cue.marks[index].start_ms
  }
  self.pause()
  self.timing.drag = Some({
    index,
    initial_ms,
    lo,
    hi: hi.min(self.timing.last_ms),
    at: initial_ms,
  })
  text("tlValue", clock(initial_ms))
}

///|
fn Studio::drag_to(self : Studio, ms : Double) -> Unit {
  guard self.timing.drag is Some(d) else { return }
  d.at = ms.round().max(d.lo.to_double()).min(d.hi.to_double()).to_int()
  text("tlValue", clock(d.at))
  set_handle(d.index, self.timing.pct(d.at))
}

///|
fn Studio::finish_drag(self : Studio, commit : Bool) -> Unit {
  guard self.timing.drag is Some(d) else { return }
  self.timing.drag = None
  text("tlValue", "")
  let v = self.view
  if !commit || d.at == d.initial_ms {
    set_handle(d.index, self.timing.pct(d.initial_ms))
    return
  }
  guard v.song.drag_edge(v.row, d.index, d.at) is Some(song) else { return }
  let unit = d.index.min(song.cues[v.row].marks.length() - 1)
  self.replace({ ..v, song, unit, ms: d.at, })
}

///|
fn Studio::tap_onset(self : Studio) -> Unit {
  let t = self.timing
  let v = self.view
  let cue = v.song.cues[v.row]
  guard cue.marks.is_empty() && t.taps.length() < t.pieces.length() else {
    return
  }
  let at = if self.playing && self.wav is Some(_) { media_time() } else { v.ms }
  let left = t.pieces.length() - t.taps.length()
  let early = at < cue.start_ms ||
    (t.taps.last() is Some(last) && at - last < @moonkara.MIN_DRAG_MS)
  guard !early && (cue.end_ms - at) / @moonkara.MIN_DRAG_MS >= left else {
    notify(
      self.locale.pick(
        "请在本行内依次打点，每个单元至少 40 毫秒。", "行内で順番に記録してください。最短は 40 ミリ秒です。",
        "Mark onsets in order within this line, at least 40 ms apart.",
      ),
    )
    return
  }
  t.taps.push(at)
  if left == 1 {
    guard v.song.mark_by_taps(v.row, t.taps) is Some(song) else { return }
    self.replace({ ..v, song, unit: 0, ms: cue.start_ms, })
  } else {
    self.blocks()
  }
}

///|
fn Studio::wire_timeline(self : Studio) -> Unit {
  on("loopLine", "click", fn() {
    self.timing.looping = !self.timing.looping
    attr("loopLine", "aria-pressed", self.timing.looping.to_string())
    if self.timing.looping {
      self.pause()
      self.position(self.view.song.cues[self.view.row].start_ms, follow=false)
      self.play()
    }
  })
  on("tlPunch", "click", fn() { self.tap_onset() })
  on("tlClear", "click", fn() {
    self.timing.taps.clear()
    self.blocks()
  })
  bind_track(
    fn(i) { self.grab_edge(i) },
    fn(frac) {
      if self.timing.drag is Some(d) {
        self.drag_to(
          d.initial_ms.to_double() + frac * self.timing.width().to_double(),
        )
      }
    },
    fn(ok) { self.finish_drag(ok) },
    fn(x) { self.jump_on_track(x) },
    fn(i, delta) {
      self.grab_edge(i)
      if self.timing.drag is Some(d) {
        self.drag_to(d.initial_ms.to_double() + delta.to_double())
        self.finish_drag(true)
      }
    },
    fn() { self.tap_onset() },
  )
}
