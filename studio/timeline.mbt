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
  mut zoom : Int32
  mut following : Bool
  mut full_start : Int32
  mut full_end : Int32
  mut row : Int32
  mut unit : Int32
  mut playhead : Int32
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
    zoom: 1,
    following: true,
    full_start: 0,
    full_end: 1,
    row: -1,
    unit: -1,
    playhead: -1,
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
  pan : (Double) -> Unit,
) -> Unit =
  #| (start, move, finish, seek, nudge, tap, pan) => {
  #|   const track = document.getElementById("tlTrack");
  #|   let active = null;
  #|   let swipe = null;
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
  #|     if (e.button !== 0 || active || swipe) return;
  #|     let node = e.target.closest("[data-edge]");
  #|     suppressClick = !!node;
  #|     if (!node) {
  #|       if (track.dataset.zoomed === "true") {
  #|         swipe = {id:e.pointerId, x:e.clientX};
  #|         track.setPointerCapture(e.pointerId);
  #|       }
  #|       return;
  #|     }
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
  #|     if (swipe?.id === e.pointerId) {
  #|       const dx = swipe.x-e.clientX;
  #|       if (!suppressClick && Math.abs(dx)<5) return;
  #|       suppressClick = true;
  #|       // Keep any sub-millisecond movement for the next event.
  #|       const scale = Number(track.dataset.duration) / track.clientWidth;
  #|       const step = Math.round(dx * scale);
  #|       if (step) { swipe.x -= step / scale; pan(step); }
  #|     }
  #|   };
  #|   const jump = e => seek((e.clientX-track.getBoundingClientRect().left-track.clientLeft)/track.clientWidth);
  #|   track.onpointerup = e => {
  #|     if (swipe?.id === e.pointerId) {
  #|       swipe = null;
  #|       // A tap immediately after a touch swipe can lack a synthetic click.
  #|       if (!suppressClick) jump(e);
  #|       suppressClick = true;
  #|       return;
  #|     }
  #|     if (active?.id !== e.pointerId) return;
  #|     move((e.clientX-active.x)/active.width);
  #|     end(true);
  #|   };
  #|   track.onpointercancel = track.onlostpointercapture = e => {
  #|     if (swipe?.id === e.pointerId) swipe = null;
  #|     if (active?.id === e.pointerId) end(false);
  #|   };
  #|   // Ignore the synthetic click delivered to the capture target after dragging.
  #|   track.onclick = e => {
  #|     if (e.target.closest("[data-edge]") || suppressClick) {
  #|       suppressClick = false;
  #|       return;
  #|     }
  #|     jump(e);
  #|   };
  #|   track.closest(".tlPanel").addEventListener("keydown", e => {
  #|     if (active || swipe || e.metaKey || e.ctrlKey || e.altKey) return;
  #|     const button = ({"+":"tlZoomIn","=":"tlZoomIn","-":"tlZoomOut","0":"tlZoomReset",
  #|       PageUp:"tlPanLeft",PageDown:"tlPanRight"})[e.key];
  #|     if (button && typeof button === "string") {
  #|       e.preventDefault();
  #|       const wasEdge = e.target.closest("[data-edge]");
  #|       document.getElementById(button).click();
  #|       if (wasEdge) (document.getElementById(wasEdge.id) ?? track).focus({preventScroll:true});
  #|       return;
  #|     }
  #|     if (!e.target.matches("[data-edge]")) return;
  #|     if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
  #|     e.preventDefault();
  #|     const i = Number(e.target.dataset.edge);
  #|     nudge(i, (e.key === "ArrowLeft" ? -1 : 1)*(e.shiftKey ? 1 : 10));
  #|     document.getElementById("tlEdge"+i)?.focus({preventScroll:true});
  #|   });
  #|   window.addEventListener("keydown", e => {
  #|     if (e.key === "Escape" && active) { end(false); return; }
  #|     if (e.code !== "KeyT" || active || swipe || e.repeat || e.altKey || e.metaKey || e.ctrlKey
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
extern "js" fn paint_peaks(
  bins : FixedArray[Double],
  offset : Int32,
  length : Int32,
  duration : Int32,
) -> Unit =
  #| (bins, offset, length, duration) => {
  #|   const graph = document.getElementById("tlWave");
  #|   graph.width = 2700;
  #|   graph.height = 110;
  #|   const ctx = graph.getContext("2d");
  #|   ctx.fillStyle = "#c9bbff";
  #|   // The first and last 10 ms bins can be cut off by a zoomed view.
  #|   const scale = graph.width / duration;
  #|   const step = length * 10 * scale / bins.length;
  #|   const width = step - Math.min(4, step * 0.22);
  #|   bins.forEach((v,i) => ctx.fillRect(i*step-offset*scale,55-v*53,width,v*106));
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
fn TimingEditor::visible(self : TimingEditor, ms : Int32) -> Bool {
  self.first_ms <= ms && ms <= self.last_ms
}

///|
/// The viewport lives in the editor only. Its bounds are absolute times
/// and never enter the LRC, undo stack, or the audio playback position.
fn TimingEditor::zoom_width(self : TimingEditor) -> Int32 {
  (self.full_end - self.full_start - 1) / self.zoom + 1
}

///|
fn TimingEditor::set_window(self : TimingEditor, start : Int32) -> Unit {
  let width = self.zoom_width()
  self.first_ms = start.max(self.full_start).min(self.full_end - width)
  self.last_ms = self.first_ms + width
}

///|
fn TimingEditor::center(self : TimingEditor, anchor : Int32) -> Unit {
  self.set_window(anchor - self.zoom_width() / 2)
}

///|
fn Studio::zoom_track(self : Studio, factor : Int32) -> Unit {
  let t = self.timing
  guard t.drag is None && factor != t.zoom else { return }
  let v = self.view
  let cue = v.song.cues[v.row]
  let focus = if t.visible(v.ms) {
    v.ms
  } else if cue.marks.get(v.unit) is Some(mark) && t.visible(mark.start_ms) {
    mark.start_ms
  } else {
    t.time(0.5)
  }
  t.zoom = factor
  t.center(focus)
  self.render_window()
}

///|
fn Studio::pan_track(self : Studio, offset : Double) -> Unit {
  let t = self.timing
  guard t.zoom > 1 && t.drag is None else { return }
  // Bound the sum in Double to avoid integer overflow near the LRC limit.
  let start = (t.first_ms.to_double() + offset)
    .round()
    .max(t.full_start.to_double())
    .min((t.full_end - t.width()).to_double())
    .to_int()
  if start != t.first_ms {
    if self.playing {
      t.following = false
    }
    t.set_window(start)
    self.render_window()
  }
}

///|
fn Studio::cursor(self : Studio) -> Unit {
  let t = self.timing
  let at = self.view.ms
  let moved = at != t.playhead
  t.playhead = at
  if t.zoom > 1 &&
    t.drag is None &&
    !t.visible(at) &&
    at >= t.full_start &&
    at <= t.full_end &&
    (if self.playing { t.following } else { moved }) {
    // Move the viewport only as the playhead leaves its current bounds.
    t.center(at)
    self.render_window()
    return
  }
  place_cursor(t.pct(at))
}

///|
fn Studio::timeline_labels(self : Studio) -> Unit {
  let l = self.locale
  text("tlLoopLabel", l.pick("单行循环", "行をループ", "Loop line"))
  title(
    "tlZoom",
    l.pick(
      "缩放时间轴", "タイムラインの拡大縮小", "Timeline zoom",
    ),
  )
  title("tlZoomIn", l.pick("放大 (+)", "拡大 (+)", "Zoom in (+)"))
  title("tlZoomOut", l.pick("缩小 (−)", "縮小 (−)", "Zoom out (−)"))
  title(
    "tlZoomReset",
    l.pick("恢复整行视图 (0)", "行全体を表示 (0)", "Fit line (0)"),
  )
  title(
    "tlPanLeft",
    l.pick(
      "向前半屏 (Page Up)", "半画面戻る (Page Up)", "Pan back half a view (Page Up)",
    ),
  )
  title(
    "tlPanRight",
    l.pick(
      "向后半屏 (Page Down)", "半画面進む (Page Down)", "Pan forward half a view (Page Down)",
    ),
  )
  title(
    "tlSlide",
    l.pick(
      "拖动以平移时间轴", "ドラッグして表示範囲を変更", "Drag to pan the timeline",
    ),
  )
  text("tlFollow", l.pick("跟随播放", "再生に追従", "Follow"))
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
  paint_peaks(bins.map(h => h / peak), t.first_ms % 10, count, t.width())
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
    let x = t.pct(cue.start_ms).max(0.0)
    let y = (100.0 - t.pct(cue.end_ms)).max(0.0)
    out.write_string(
      "<div class=\"tlBand\" style=\"left:\{x}%;right:\{y}%\"><span>\{escape_text(cue.text)}</span></div>",
    )
    for at in t.taps {
      if !t.visible(at) {
        continue
      }
      out.write_string(
        "<span class=\"tlEdge recorded\" style=\"left:\{t.pct(at)}%\"></span>",
      )
    }
  } else {
    text(
      "tlHelp",
      if t.zoom > 1 {
        l.pick(
          "拖动分界线调时，拖动刻度尺平移视图。", "境界をドラッグして調整。目盛りをドラッグして移動。",
          "Drag a boundary to adjust timing or the ruler to pan.",
        )
      } else {
        l.pick(
          "拖动分界线调整时间，点击轨道定位。", "境界をドラッグして調整。クリックで移動。",
          "Drag a boundary to adjust timing. Click the track to seek.",
        )
      },
    )
    for i, m in cue.marks {
      if m.start_ms > t.last_ms {
        break
      }
      if cue.unit_end(i) < t.first_ms {
        continue
      }
      let x = t.pct(m.start_ms).max(0.0)
      let y = (100.0 - t.pct(cue.unit_end(i))).max(0.0)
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
      if at > t.last_ms {
        break
      }
      if at < t.first_ms {
        continue
      }
      guard v.song.edge_range(v.row, i) is Some((lo, hi)) else { continue }
      out.write_string(
        "<span id=\"tlEdge\{i}\" class=\"tlEdge\" data-edge=\"\{i}\" role=\"slider\" tabindex=\"0\" aria-label=\"\{label} \{i+1}\" aria-valuemin=\"\{lo}\" aria-valuemax=\"\{hi.min(t.full_end)}\" aria-valuenow=\"\{at}\" title=\"\{clock(at)}\" style=\"left:\{t.pct(at)}%\"></span>",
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
  let left = (cue.start_ms - pad).max(0)
  let right = cue.end_ms + (2147483647 - cue.end_ms).min(pad)
  let v = self.view
  let selected = if cue.marks.get(v.unit) is Some(mark) {
    mark.start_ms
  } else {
    cue.start_ms
  }
  if t.row != v.row || t.full_start != left || t.full_end != right {
    t.full_start = left
    t.full_end = right
    t.center(
      if v.ms >= cue.start_ms && v.ms <= cue.end_ms {
        v.ms
      } else {
        selected
      },
    )
  } else if (t.unit != v.unit || v.ms == selected) && !t.visible(selected) {
    t.center(selected)
  }
  t.unit = v.unit
  t.row = v.row
  self.render_window()
  let valid = cue.end_ms.min(self.duration) - cue.start_ms >=
    @moonkara.MIN_DRAG_MS
  disable("loopLine", !valid)
  if !valid {
    t.looping = false
  }
  attr("loopLine", "aria-pressed", t.looping.to_string())
}

///|
fn Studio::render_window(self : Studio) -> Unit {
  let t = self.timing
  text("tlZoomReset", "\{t.zoom}×")
  disable("tlZoomIn", t.zoom == 8)
  disable("tlZoomOut", t.zoom == 1)
  hide("tlPan", t.zoom == 1)
  attr("tlTrack", "data-zoomed", (t.zoom > 1).to_string())
  attr("tlTrack", "data-duration", t.width().to_string())
  attr("tlFollow", "aria-pressed", t.following.to_string())
  disable("tlPanLeft", t.first_ms == t.full_start)
  disable("tlPanRight", t.last_ms == t.full_end)
  attr("tlSlide", "max", (t.full_end - t.full_start - t.width()).to_string())
  attr("tlSlide", "style", "--span:\{100.0 / t.zoom.to_double()}%")
  attr(
    "tlSlide",
    "aria-valuetext",
    "\{clock(t.first_ms)} – \{clock(t.last_ms)}",
  )
  set_value("tlSlide", (t.first_ms - t.full_start).to_string())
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
  place_cursor(t.pct(self.view.ms))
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
    hi: hi.min(self.timing.full_end),
    at: initial_ms,
  })
  text("tlValue", clock(initial_ms))
}

///|
fn Studio::drag_to(self : Studio, ms : Double) -> Unit {
  guard self.timing.drag is Some(d) else { return }
  d.at = ms.round().max(d.lo.to_double()).min(d.hi.to_double()).to_int()
  text("tlValue", clock(d.at))
  if self.timing.visible(d.at) {
    set_handle(d.index, self.timing.pct(d.at))
  }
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
  if !self.timing.visible(d.at) {
    self.timing.center(d.at)
  }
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
  let t = self.timing
  on("tlZoomOut", "click", fn() { self.zoom_track((t.zoom / 2).max(1)) })
  on("tlZoomReset", "click", fn() { self.zoom_track(1) })
  on("tlZoomIn", "click", fn() { self.zoom_track((t.zoom * 2).min(8)) })
  on("tlPanLeft", "click", fn() { self.pan_track(-(t.width() / 2).to_double()) })
  on("tlPanRight", "click", fn() { self.pan_track((t.width() / 2).to_double()) })
  on("tlSlide", "input", fn() {
    self.pan_track(
      (integer("tlSlide") - (t.first_ms - t.full_start)).to_double(),
    )
  })
  on("tlFollow", "click", fn() {
    t.following = !t.following
    if t.following {
      t.center(self.view.ms)
    }
    self.render_window()
  })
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
          (d.initial_ms.to_double() + frac * t.width().to_double())
          .max(t.first_ms.to_double())
          .min(t.last_ms.to_double()),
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
    fn(ms) { self.pan_track(ms) },
  )
}
