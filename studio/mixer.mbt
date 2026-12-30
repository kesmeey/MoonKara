///|
/// A slot keeps the mutable editing tools private to one lyric track. The
/// player, media, dictionary engine and playback time are shared.
priv struct Slot {
  mut track : @workspace.Track
  mut part_audio : PartAudio?
  mut words : Map[String, String]
  mut guides : Array[GuideLine]
  history : Array[HistoryEntry]
  review : ReviewState
  timing : TimingEditor
}

///|
priv struct Mixer {
  mut slots : Array[Slot]
  mut active : Int32
  mut epoch : Int32
}

///|
fn Mixer::current(self : Mixer) -> Slot {
  self.slots[self.active]
}

///|
fn new_slot(track : @workspace.Track) -> Slot {
  let s = track.session
  let words = match @reading.dictionary(s.readings) {
    Ok(dict) => dict
    Err(_) => {}
  }
  {
    track,
    part_audio: None,
    words,
    history: [],
    review: review_state(evidence=s.evidence),
    timing: timeline_state(),
    guides: guides_for(s.song, s.settings, words, s.notes),
  }
}

///|
fn Studio::keep_track(self : Studio) -> Unit {
  let slot = self.mixer.current()
  slot.track = { ..slot.track, session: self.active_session(), }
  slot.words = self.dictionary
  slot.guides = self.guides
}

///|
fn Studio::activate(self : Studio, index : Int32, ms : Int32) -> Unit {
  let m = self.mixer
  m.active = index
  m.epoch += 1
  let slot = m.current()
  let s = slot.track.session
  self.history = slot.history
  self.review = slot.review
  self.timing = slot.timing
  self.timing.looping = false
  self.timing.drag = None
  self.settings = s.settings
  self.dictionary_text = s.readings
  self.dictionary = slot.words
  self.guides = slot.guides
  self.plain = s.plain
  self.view = {
    song: s.song,
    notes: s.notes,
    name: s.name,
    row: s.row,
    unit: s.unit,
    ms,
  }
}

///|
fn Studio::switch_track(self : Studio, index : Int32) -> Unit {
  let m = self.mixer
  guard index >= 0 && index < m.slots.length() && index != m.active else {
    return
  }
  self.pause()
  self.keep_track()
  self.activate(index, self.view.ms)
  set_value("offset", "0")
  self.redraw()
}

///|
fn Studio::track_duration(self : Studio, initial : Int32) -> Int32 {
  let mut duration = initial
  for i, slot in self.mixer.slots {
    if i != self.mixer.active {
      for c in slot.track.session.song.cues {
        duration = duration.max(c.end_ms)
      }
    }
  }
  duration
}

///|
fn Studio::export_tracks(self : Studio, format~ : String = "ass") -> String {
  self.keep_track()
  let tracks : Array[@ass.Track] = []
  for slot in self.mixer.slots {
    if slot.track.visible {
      let s = slot.track.session
      tracks.push({
        cues: s.song.cues,
        settings: s.settings,
        dictionary: slot.words,
      })
    }
  }
  if format != "ass" {
    return @ass.captions(tracks, web=format == "vtt")
  }
  @ass.render_tracks(
    tracks,
    notes=self.mixer.slots
      .filter(slot => slot.track.visible)
      .map(slot => slot.track.session.notes),
  )
}

///|
/// Non-active tracks use the same elapsed time and the same renderer, with
/// their own placement, sizes and dictionary. Never change their selection.
fn Studio::companion_captions(self : Studio, t : Int32) -> Unit {
  for i, slot in self.mixer.slots {
    if i == self.mixer.active || !slot.track.visible {
      continue
    }
    let s = slot.track.session
    markup(
      "companion" + i.to_string(),
      visible_lines(s.song, t, slot.guides, s.settings),
    )
  }
}

///|
/// Keep same-anchor lines readable without measuring every animation frame.
/// Use document order, independent of which track is currently editable.
extern "js" fn stack_captions(active : Int32) -> Unit =
  #| active => {
  #|   const others = document.getElementById("others");
  #|   const edit = document.getElementById("captions");
  #|   const picture = document.getElementById("picture");
  #|   others.resize?.disconnect();
  #|   others.anchorObserver?.disconnect();
  #|   const layers = [...others.children, edit].sort((a,b) =>
  #|     (a===edit ? active : +a.id.slice(9)) - (b===edit ? active : +b.id.slice(9)));
  #|   const layout = () => {
  #|     const positions = layers.map(el => Number(el===edit ? picture.dataset.anchor : el.dataset.anchor));
  #|     const heights = layers.map(el => el.offsetHeight);
  #|     layers.forEach((el,i) => {
  #|       const anchor = positions[i];
  #|       let before = 0, after = 0;
  #|       for(let j=0;j<layers.length;j++) {
  #|         if (anchor !== positions[j] || !heights[j]) continue;
  #|         if (j<i) before += heights[j]+4;
  #|         if (j>i) after += heights[j]+4;
  #|       }
  #|       const dy = anchor<4 ? -before : anchor>6 ? before : (before-after)/2;
  #|       el.style.translate = dy ? "0 "+dy+"px" : "";
  #|     });
  #|   };
  #|   if (layers.length === 1) { edit.style.translate=""; return; }
  #|   others.resize = new ResizeObserver(layout);
  #|   layers.forEach(el => others.resize.observe(el));
  #|   others.anchorObserver = new MutationObserver(layout);
  #|   others.anchorObserver.observe(picture,{attributes:true,attributeFilter:["data-anchor"]});
  #| }

///|
fn Studio::track_layout(self : Studio) -> Unit {
  let l = self.locale
  let options = StringBuilder()
  let others = StringBuilder()
  for i, slot in self.mixer.slots {
    let t = slot.track
    let suffix = if t.visible {
      ""
    } else {
      l.pick("（隐藏）", "（非表示）", " (hidden)")
    }
    let label = if self.mixer.slots.count_if(other => other.track.role == t.role) >
      1 &&
      !t.session.name.is_empty() {
      escape_text(t.session.name)
    } else {
      role_name(l, t.role)
    }
    options.write_string(
      "<option value=\"\{i}\">\{i+1} · \{label}\{suffix}</option>",
    )
    if i != self.mixer.active && t.visible {
      let s = t.session.settings
      others.write_string(
        "<div id=\"companion\{i}\" class=\"extraCaption\" data-anchor=\"\{s.anchor}\" style=\"\{caption_style(s)}\"></div>",
      )
    }
  }
  markup("others", others.to_string())
  stack_captions(self.mixer.active)
  markup("trackSelect", options.to_string())
  set_value("trackSelect", self.mixer.active.to_string())
  disable("trackSelect", self.mixer.slots.length() == 1)
}

///|
fn Studio::default_track_style(self : Studio, role : String) -> @ass.Style {
  let s = self.settings
  let anchors = [8, 2, 5, 7, 9, 1, 3, 4, 6]
  let mut anchor = 8
  for n in anchors {
    if !self.mixer.slots.any(slot => slot.track.session.settings.anchor == n) {
      anchor = n
      break
    }
  }
  let translation = role == "translation"
  let accent = match role {
    "translation" => "#91E7FA"
    "harmony" => "#FFADCD"
    "duet" => "#A4F5CA"
    _ => s.accent
  }
  @ass.style(
    s.base,
    accent,
    if translation {
      (s.size * 3 / 4).max(36)
    } else {
      s.size
    },
    if translation {
      @ass.Off
    } else {
      s.guide
    },
    effect=s.effect,
    placement=s.placement,
    anchor~,
    outline=s.outline,
    shadow=s.shadow,
    fade=s.fade,
    rim=s.rim,
    font=s.font,
  ).unwrap()
}

///|
fn Studio::add_track(self : Studio, copy : Bool) -> Unit {
  let m = self.mixer
  guard m.slots.length() < 4 else { return }
  let l = self.locale
  let role = value("newRole")
  let input = value("newText")
  let song = if copy {
    self.view.song
  } else if @moonkara.looks_untimed(input) {
    match self.view.song.parallel_text(input) {
      Err(_) => {
        let count = self.view.song.cues.length()
        text(
          "trackError",
          l.pick(
            "请粘贴 \{count} 行非空歌词，或使用带时间的 LRC。",
            "空行を除いて \{count} 行の歌詞、または時刻付き LRC を入力してください。",
            "Enter \{count} nonempty lines, or use timed LRC.",
          ),
        )
        return
      }
      Ok(project) => project
    }
  } else {
    match @moonkara.from_lrc(input) {
      Err(error) => {
        text("trackError", l.diagnostic(error))
        return
      }
      Ok(project) => project
    }
  }
  let title = value("newName").trim().to_owned()
  let name = if title.is_empty() { role_name(l, role) } else { title }
  let session : @workspace.Session = {
    ..self.active_session(),
    evidence: @workspace.no_evidence(),
    song,
    notes: if copy {
      self.view.notes
    } else {
      @reading.empty_notes()
    },
    name,
    settings: self.default_track_style(role),
    plain: if copy {
      self.plain
    } else {
      ""
    },
    row: 0,
    unit: 0,
  }
  m.slots.push(new_slot({ session, role, visible: true, }))
  self.switch_track(m.slots.length() - 1)
  set_value("newText", "")
  set_value("newName", "")
  tool_panel("trackPanel", false)
}

///|
fn Studio::remove_track(self : Studio, index : Int32) -> Unit {
  let m = self.mixer
  guard m.slots.length() > 1 && m.slots.get(index) is Some(slot) else { return }
  let name = slot.track.session.name
  guard session_confirm(
    self.locale.pick(
      "删除「\{name}」及其编辑记录？此操作无法撤销。",
      "「\{name}」と編集履歴を削除しますか？取り消せません。",
      "Delete “\{name}” and its edit history? This cannot be undone.",
    ),
  ) else {
    return
  }
  self.keep_track()
  ignore(m.slots.remove(index))
  let next = if index < m.active {
    m.active - 1
  } else {
    m.active.min(m.slots.length() - 1)
  }
  self.activate(next, self.view.ms)
  if !m.slots.any(item => item.track.visible) {
    let current = m.current()
    current.track = { ..current.track, visible: true, }
  }
  self.redraw()
  self.track_list()
}
