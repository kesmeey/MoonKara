///|
fn Studio::pause(self : Studio) -> Unit {
  self.playing = false
  self.generation += 1
  media_stop()
  self.sync_video()
  self.play_label()
}

///|
fn Studio::tick(self : Studio, token : Int32, epoch : Double) -> Unit {
  if self.generation != token || !self.playing {
    return
  }
  let ms = if self.wav is Some(_) {
    media_time()
  } else {
    (now() - epoch).min(self.duration.to_double()).to_int()
  }
  if self.repeat_line(ms) {
    return
  }
  self.position(ms, follow=true)
  if ms >= self.duration {
    self.pause()
  } else {
    frame(fn() { self.tick(token, epoch) })
  }
}

///|
fn Studio::play(self : Studio) -> Unit {
  self.close_anchors()
  self.prepare_loop()
  if self.view.ms >= self.duration {
    self.position(0, follow=true)
  }
  self.playing = true
  self.play_label()
  let token = self.generation
  if self.wav is Some(_) {
    media_play(self.view.ms, fn() {
      if token == self.generation {
        self.pause()
        notify(
          self.locale.pick(
            "无法播放音频", "音声を再生できません", "Audio playback failed",
          ),
        )
      }
    })
    self.sync_video()
  }
  let epoch = now() - self.view.ms.to_double()
  frame(fn() { self.tick(token, epoch) })
}

///|
fn Studio::seek(self : Studio, ms : Int32, follow~ : Bool) -> Unit {
  let continue_playing = self.playing && ms < self.duration
  self.pause()
  self.position(ms, follow~)
  if continue_playing {
    self.play()
  }
}

///|
fn Studio::choose(self : Studio, row : Int32) -> Unit {
  let cue = self.view.song.cues[row]
  self.view = { ..self.view, row, unit: 0, }
  self.editor()
  self.seek(cue.start_ms, follow=false)
}

///|
fn Studio::replace(
  self : Studio,
  next : Snapshot,
  evidence? : Array[(Int32, Int32)],
  word_change? : (String, String),
  estimated? : Array[Int32],
) -> Unit {
  self.pause()
  let v = self.view
  for i in v.notes.locked {
    if !v.song.same_timing(next.song, i) {
      notify(
        self.locale.pick(
          "第 \{i+1} 行已锁定，请先解锁。",
          "\{i+1} 行目のロックを解除してください。",
          "Unlock line \{i+1} before changing its timing.",
        ),
      )
      self.redraw()
      return
    }
  }
  let pins = next.notes.pins.filter(p => {
    next.song.cues.get(p.row) is Some(c) &&
    p.fits(c.text) &&
    v.song.cues[p.row].text == c.text
  })
  let next = { ..next, notes: { ..next.notes, pins, }, }
  self.commit_snapshot(next, evidence?, word_change?, estimated?)
}

///|
/// Both callers validate their own row mapping before recording one undo
/// step. Edition changes may move a locked row to a different index.
fn Studio::commit_snapshot(
  self : Studio,
  next : Snapshot,
  evidence? : Array[(Int32, Int32)],
  word_change? : (String, String),
  estimated? : Array[Int32],
) -> Unit {
  let v = self.view
  if self.history.length() >= 50 {
    ignore(self.history.remove(0))
  }
  let r = self.review
  self.history.push({
    word_change,
    estimated: r.estimated,
    view: self.view,
    weak: r.weak,
    epoch: r.epoch,
  })
  r.estimated = estimated.unwrap_or_else(fn() {
    r.estimated.filter(i => {
      v.song.same_timing(next.song, i) &&
      v.song.cues[i].text == next.song.cues[i].text
    })
  })
  r.weak = match evidence {
    Some(entries) => entries
    None => self.retained_evidence(next.song)
  }
  self.view = next
  self.redraw()
}

///|
fn Studio::load_lyrics(
  self : Studio,
  name : String,
  input : String,
  modal~ : Bool,
) -> Unit {
  match @moonkara.from_lrc(input) {
    Err(_) if @moonkara.looks_untimed(input) && input.length() <= 65536 => {
      if modal {
        dialog(false)
      }
      self.plain = input
      self.autosave()
      self.open_alignment(WholeSong)
    }
    Err(err) => {
      let reason = self.locale.diagnostic(err)
      if modal {
        text("rawError", reason)
      } else {
        notify(reason)
      }
    }
    Ok(song) => {
      if modal {
        dialog(false)
      }
      self.replace(
        {
          song,
          notes: self.view.notes,
          name,
          row: 0,
          unit: 0,
          ms: song.cues[0].start_ms,
        },
        evidence=[],
        estimated=[],
      )
    }
  }
}

///|
fn Studio::load_wave(self : Studio, name : String, data : Bytes) -> Unit {
  match @audio.decode_wav(data) {
    Err(code) => notify(self.locale.reason(code))
    Ok(audio) => {
      self.pause()
      self.wav = Some(audio)
      self.raw_wav = Some(data)
      self.wav_name = name
      attach(data)
      let bins = FixedArray::make(200, 0.0)
      let mut peak = 0.001
      for i, h in audio.energy {
        let j = (i.to_double() * 200.0 / audio.energy.length().to_double()).to_int()
        bins[j] = bins[j].max(h)
        peak = peak.max(h)
      }
      waveform(bins.map(h => h / peak))
      self.redraw()
    }
  }
}

///|
fn Studio::estimate(self : Studio) -> Unit {
  guard self.part_levels() is Some(audio) else { return }
  let { estimated, kept, skipped, project, } = if self.view.notes.locked.is_empty() {
    self.view.song.draft(audio)
  } else {
    let rows = []
    for i in 0..<self.view.song.cues.length() {
      if !self.view.notes.locked.contains(i) {
        rows.push(i)
      }
    }
    self.view.song.draft(audio, rows~)
  }
  if estimated > 0 {
    let rows = self.review.estimated.copy()
    for i, c in project.cues {
      if self.view.song.cues[i].marks.is_empty() && !c.marks.is_empty() {
        rows.push(i)
      }
    }
    self.replace({ ..self.view, song: project, unit: 0, }, estimated=rows)
  }
  notify(
    self.locale.pick(
      "已估算 \{estimated} 行，保留 \{kept} 行，跳过 \{skipped} 行。请试听校准草稿。",
      "推定 \{estimated} 行、維持 \{kept} 行、スキップ \{skipped} 行。再生してご確認ください。",
      "Estimated \{estimated}, kept \{kept}, skipped \{skipped}. Review this draft by ear.",
    ),
  )
}

///|
fn Studio::shift(self : Studio, delta : Int32, row : Int32) -> Unit {
  self.pause()
  match self.view.song.shift(delta) {
    Some(song) => {
      if delta != 0 {
        self.replace({
          ..self.view,
          song,
          row,
          unit: 0,
          ms: song.cues[row].start_ms,
        })
      }
      set_value("offset", "0")
    }
    None =>
      notify(
        self.locale.pick(
          "请使用整数毫秒，偏移后的时间不能为负或溢出。", "移動後の時刻が有効な範囲になるように整数を指定してください。",
          "Use an integer shift that keeps all times within range.",
        ),
      )
  }
}

///|
fn Studio::wire(self : Studio) -> Unit {
  self.wire_output()
  self.wire_line_tools()
  self.wire_tracks()
  self.wire_find()
  self.wire_preview()
  self.wire_review()
  self.wire_preferences()
  self.wire_speech()
  self.wire_session()
  on("language", "change", fn() {
    let code = value("language")
    self.locale = match code {
      "ja" => @ui.Ja
      "en" => @ui.En
      _ => @ui.Zh
    }
    set_language(code)
    self.redraw()
  })
  on("play", "click", fn() {
    if self.playing {
      self.pause()
    } else {
      self.play()
    }
  })
  on("media", "ended", fn() {
    if self.repeat_line(self.duration) {
      return
    }
    self.pause()
    self.position(self.duration, follow=false)
  })
  on("prev", "click", fn() { self.choose(self.view.row - 1) })
  on("next", "click", fn() { self.choose(self.view.row + 1) })
  on("seek", "input", fn() { self.seek(integer("seek"), follow=true) })
  on_index("lines", fn(i) { self.choose(i) })
  on_index("units", fn(i) {
    self.view = { ..self.view, unit: i, }
    self.display_times()
    self.seek(
      self.view.song.cues[self.view.row].marks[i].start_ms,
      follow=false,
    )
  })
  on("apply", "click", fn() {
    let v = self.view
    let start = integer("start")
    match v.song.retime(v.row, v.unit, start, integer("end")) {
      Some(song) => self.replace({ ..v, song, ms: start, })
      None =>
        notify(
          self.locale.pick(
            "请使用整数毫秒，保持行内各时间点递增。", "時刻が昇順になるよう整数ミリ秒で指定してください。",
            "Use whole milliseconds and keep boundaries in order.",
          ),
        )
    }
  })
  on("shift", "click", fn() { self.shift(integer("offset"), self.view.row) })
  on("anchor", "click", fn() {
    self.shift(self.view.ms - self.view.song.cues[0].start_ms, 0)
  })
  on("undo", "click", fn() {
    if self.history.pop() is Some(previous) {
      self.pause()
      self.view = previous.view
      self.review.estimated = previous.estimated
      if previous.word_change is Some((before, after)) &&
        self.dictionary_text == after &&
        @reading.dictionary(before) is Ok(words) {
        self.dictionary = words
        self.dictionary_text = before
        self.review.invalidate()
      }
      self.review.weak = if self.review.epoch == previous.epoch {
        previous.weak
      } else {
        []
      }
      self.redraw()
    }
  })
  on("source", "click", fn() {
    self.pause()
    set_value("input", self.view.song.to_lrc())
    text("rawError", "")
    dialog(true)
  })
  on("sample", "click", fn() {
    set_value("input", example())
    text("rawError", "")
  })
  on("update", "click", fn() {
    self.load_lyrics(self.view.name, value("input"), modal=true)
  })
  on("close", "click", fn() { dialog(false) })
  let failed = fn() {
    notify(
      self.locale.pick(
        "文件读取失败", "ファイルを読み込めません", "Unable to read file",
      ),
    )
  }
  on("import", "click", fn() {
    let epoch = self.mixer.epoch
    pick_file(
      "lyrics",
      fn(name, data) {
        if epoch != self.mixer.epoch {
          return
        }
        let input = @utf8.decode(data) catch {
          _ => {
            notify(
              self.locale.pick(
                "请使用 UTF-8 编码的歌词", "UTF-8 の歌詞を指定してください",
                "Choose UTF-8 lyrics",
              ),
            )
            return
          }
        }
        self.load_lyrics(name, input, modal=false)
      },
      failed,
    )
  })
  self.wire_media()
  on("detach", "click", fn() {
    media_cancel()
    self.replace_video("")
    self.pause()
    self.wav = None
    self.raw_wav = None
    self.wav_name = ""
    detach()
    self.redraw()
  })
  on("draft", "click", fn() { self.estimate() })
  on("ass", "click", fn() { save("MoonKara.ass", self.export_tracks()) })
  on("lrc", "click", fn() { save("MoonKara.lrc", self.view.song.to_lrc()) })
  self.wire_timeline()
  self.wire_stems()
  self.wire_live()
}

///|
extern "js" fn lex_data() -> String =
  #| () => document.getElementById("reading-lexicon").textContent

///|
fn main {
  guard @reading.install_lexicon(lex_data()) is Ok(_) else {
    abort("Invalid reading lexicon")
  }
  guard @moonkara.from_lrc(example()) is Ok(song) else {
    abort("Invalid example")
  }
  let first = song.cues[0]
  // Open just inside the sample so the two sweep colors are both visible.
  let ms = first.start_ms + (1500).min(first.end_ms - first.start_ms - 1)
  let unit = (first.marks.count_if(m => m.start_ms <= ms) - 1).max(0)
  let app : Studio = {
    live: live_desk(),
    mixer: { slots: [], active: 0, epoch: 0, },
    timing: timeline_state(),
    session: session_state(),
    plain: "",
    alignment: TimedLines,
    review: review_state(),
    settings: @ass.defaults(),
    dictionary: {},
    dictionary_text: "",
    guides: [],
    view: {
      song,
      notes: @reading.empty_notes(),
      name: "星の帰り道",
      row: 0,
      unit,
      ms,
    },
    history: [],
    locale: @ui.Zh,
    wav: None,
    raw_wav: None,
    ready: false,
    singing: false,
    busy: false,
    wav_name: "",
    video: Absent,
    duration: 1,
    playing: false,
    generation: 0,
  }
  app.mixer.slots.push(
    new_slot({ session: app.active_session(), visible: true, role: "main", }),
  )
  app.activate(0, ms)
  app.wire()
  app.restore_session()
  app.redraw()
}
