///|
priv struct Snapshot {
  notes : @reading.Notes
  song : @moonkara.Project
  name : String
  row : Int32
  unit : Int32
  ms : Int32
}

///|
priv struct Studio {
  live : LiveDesk
  session : SessionState
  mixer : Mixer
  mut plain : String
  mut alignment : AlignMode
  mut review : ReviewState
  mut timing : TimingEditor
  mut settings : @ass.Style
  mut dictionary : Map[String, String]
  mut dictionary_text : String
  mut guides : Array[GuideLine]
  mut view : Snapshot
  mut history : Array[HistoryEntry]
  mut locale : @ui.Locale
  mut wav : @audio.Envelope?
  mut raw_wav : Bytes?
  mut ready : Bool
  mut singing : Bool
  mut busy : Bool
  mut wav_name : String
  mut video : VideoMode
  mut duration : Int32
  mut playing : Bool
  mut generation : Int32
}

///|
fn escape_text(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
}

///|
fn clock(ms : Int32) -> String {
  let m = (ms / 60000).to_string().pad_start(2, '0')
  let s = (ms / 1000 % 60).to_string().pad_start(2, '0')
  let f = (ms % 1000).to_string().pad_start(3, '0')
  "\{m}:\{s}.\{f}"
}

///|
fn title(id : String, s : String) -> Unit {
  attr(id, "aria-label", s)
  attr(id, "title", s)
}

///|
fn Studio::play_label(self : Studio) -> Unit {
  let l = self.locale
  if self.playing {
    title("play", l.pick("暂停", "一時停止", "Pause"))
    attr("playPath", "d", "M5 4h5v16H5zM14 4h5v16h-5z")
  } else {
    title("play", l.pick("播放", "再生", "Play"))
    attr("playPath", "d", "M6 3v18l15-9Z")
  }
}

///|
fn Studio::labels(self : Studio) -> Unit {
  self.line_tool_labels()
  self.output_labels()
  self.live_labels()
  self.track_labels()
  self.find_labels()
  self.review_labels()
  self.preference_labels()
  self.speech_labels()
  let l = self.locale
  text("importText", l.pick("导入歌词", "歌詞を開く", "Open lyrics"))
  text("assText", l.pick("导出 ASS", "ASS 出力", "Export ASS"))
  title(
    "lrc",
    l.pick(
      "导出校准后的 LRC", "補正した LRC を保存", "Export normalized LRC",
    ),
  )
  text("trackTitle", l.pick("歌词轨道", "歌詞トラック", "Lyrics"))
  text("sourceText", l.pick("编辑文本", "歌詞を編集", "Edit text"))
  text(
    "editorTitle",
    l.pick("逐字校准", "タイミング調整", "Timing editor"),
  )
  text("startText", l.pick("开始 (ms)", "開始 (ms)", "Start (ms)"))
  text("endText", l.pick("结束 (ms)", "終了 (ms)", "End (ms)"))
  text("apply", l.pick("更新单元", "反映", "Apply"))
  text("undoText", l.pick("撤销", "元に戻す", "Undo"))
  text(
    "shiftText",
    l.pick("整体偏移 (ms)", "全体の移動 (ms)", "Shift all (ms)"),
  )
  text("shift", l.pick("平移", "移動", "Shift"))
  text(
    "anchor",
    l.pick(
      "首行移到此处", "先頭行をここへ", "Align first line here",
    ),
  )
  title(
    "anchor",
    l.pick(
      "平移全部歌词，让第一行从当前播放位置开始", "すべての歌詞を移動し、先頭行を再生位置に合わせます",
      "Shift every line so the first row starts at the playhead",
    ),
  )
  title(
    "detach",
    l.pick("移除音视频", "音源・動画を外す", "Remove media"),
  )
  hide("detach", self.wav is None)
  text(
    "hint",
    l.pick(
      "点击歌词或单元定位。整体偏移填正数延后，负数提前。",
      "行や単位をクリックして移動。正の値で遅く、負の値で早くなります。",
      "Select a line or unit to seek. Positive shifts delay lyrics. Negative shifts advance them.",
    ),
  )
  text(
    "local",
    l.pick("仅在本机处理", "ローカル処理", "Processed locally"),
  )
  text(
    "draft",
    l.pick("估算逐字时间", "タイミング推定", "Estimate timing"),
  )
  title("prev", l.pick("上一行", "前の行", "Previous line"))
  title("next", l.pick("下一行", "次の行", "Next line"))
  title("seek", l.pick("定位", "再生位置", "Seek"))
  title("close", l.pick("关闭", "閉じる", "Close"))
  text(
    "rawTitle",
    l.pick(
      "编辑歌词 · LRC 或纯文本", "歌詞を編集 · LRC / テキスト",
      "Edit lyrics · LRC or plain text",
    ),
  )
  title("input", l.pick("歌词文本", "歌詞テキスト", "Lyrics text"))
  text(
    "sample",
    l.pick("填入日语示例", "日本語サンプル", "Japanese example"),
  )
  text(
    "update",
    l.pick("检查并应用", "確認して反映", "Validate and apply"),
  )
  self.play_label()
  self.preview_labels()
  if self.wav is Some(_) {
    text("wavName", self.wav_name)
  } else {
    text("wavName", l.pick("载入音视频", "音源を開く", "Open media"))
  }
  self.timeline_labels()
  self.stems_labels()
  self.media_labels()
  self.session_labels()
}

///|
fn Studio::display_times(self : Studio) -> Unit {
  let v = self.view
  let cue = v.song.cues[v.row]
  let i = v.unit
  if !cue.marks.is_empty() {
    select_item("units", i)
    set_value("start", cue.marks[i].start_ms.to_string())
    set_value("end", cue.unit_end(i).to_string())
  }
  self.draw_timeline()
  self.review_note()
}

///|
fn Studio::editor(self : Studio) -> Unit {
  let v = self.view
  let cue = v.song.cues[v.row]
  self.line_tool_labels()
  select_item("lines", v.row)
  disable("prev", v.row == 0)
  disable("next", v.row + 1 == v.song.cues.length())
  text(
    "position",
    "\{v.row+1} / \{v.song.cues.length()}   ·   \{clock(cue.start_ms)} – \{clock(cue.end_ms)}",
  )
  hide("times", cue.marks.is_empty())
  let out = StringBuilder()
  if cue.marks.is_empty() {
    let plain = self.locale.pick(
      "按 T 逐个打点，也可载入音频估算或在“编辑文本”中添加逐字标签。",
      "T キーで時刻を打ち込むか、音声から推定するか、歌詞を直接編集できます。",
      "Press T to tap each beat, load audio to estimate timing, or add timestamps in Edit text.",
    )
    out.write_string("<span class=\"plain\">\{plain}</span>")
  } else {
    for i, mark in cue.marks {
      let length = cue.unit_end(i) - mark.start_ms
      let flag = if self.review.by_unit.contains((v.row, i)) {
        " flagged"
      } else {
        ""
      }
      out.write_string(
        "<button class=\"piece\{flag}\" data-i=\"\{i}\"><span>\{escape_text(mark.text)}</span><small>\{length} ms</small></button>",
      )
    }
  }
  markup("units", out.to_string())
  self.display_times()
}

///|
fn Studio::position(self : Studio, ms : Int32, follow~ : Bool) -> Unit {
  let t = ms.max(0).min(self.duration)
  let v = self.view
  let mut row = -1
  for i, cue in v.song.cues {
    if cue.start_ms > t {
      break
    }
    if t < cue.end_ms {
      if row < 0 || i == v.row {
        row = i
      }
    }
  }
  self.view = { ..v, ms: t, }
  if follow && row >= 0 && row != v.row {
    self.view = { ..self.view, row, unit: 0, }
    self.editor()
  }
  let cue = v.song.cues[self.view.row]
  let mut sounding = -1
  if t < cue.end_ms {
    for i, mark in cue.marks {
      if mark.start_ms > t {
        break
      }
      sounding = i
    }
  }
  highlight(sounding)
  markup(
    "captions",
    if self.mixer.current().track.visible {
      visible_lines(v.song, t, self.guides, self.settings)
    } else {
      ""
    },
  )
  self.companion_captions(t)
  self.show_countdown(t)
  text("current", clock(t))
  progress(t, self.duration)
  self.sync_video()
  self.cursor()
}

///|
fn Studio::redraw(self : Studio) -> Unit {
  let v = self.view
  self.refresh_review()
  let s = self.settings
  self.guides = guides_for(v.song, s, self.dictionary, v.notes)
  self.keep_track()
  attr("captions", "style", caption_style(s))
  let count = v.song.cues.length()
  let marked = v.song.timed_count()
  text(
    "summary",
    self.locale.pick(
      "\{count} 行 · 逐字 \{marked} 行",
      "\{count} 行 · 時刻付き \{marked} 行",
      "\{count} lines · \{marked} timed",
    ),
  )
  text("name", v.name)
  disable("undo", self.history.is_empty())
  disable("draft", self.wav is None || marked == count)
  let out = StringBuilder()
  let mut duration = 1
  for i, cue in v.song.cues {
    duration = duration.max(cue.end_ms)
    let lock = if v.notes.locked.contains(i) { " ◆" } else { "" }
    let flag = if self.review.by_line.contains(i) { " flagged" } else { "" }
    out.write_string(
      "<button class=\"line\{flag}\" data-i=\"\{i}\"><span class=\"time\">\{clock(cue.start_ms)}\{lock}</span><span class=\"word\">\{escape_text(cue.text)}</span></button>",
    )
  }
  markup("lines", out.to_string())
  self.duration = match self.wav {
    Some(audio) => audio.duration_ms
    None => self.track_duration(duration)
  }
  text("duration", clock(self.duration))
  self.labels()
  self.editor()
  self.position(v.ms, follow=false)
  self.autosave()
}
