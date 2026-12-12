///|
priv struct Snapshot {
  song : @moonkara.Project
  name : String
  row : Int32
  unit : Int32
  ms : Int32
}

///|
priv struct Studio {
  timing : TimingEditor
  mut settings : @ass.Style
  mut dictionary : Map[String, String]
  mut dictionary_text : String
  mut guides : Array[String]
  mut view : Snapshot
  history : Array[Snapshot]
  mut locale : @ui.Locale
  mut wav : @audio.Envelope?
  mut raw_wav : Bytes?
  mut ready : Bool
  mut singing : Bool
  mut busy : Bool
  mut wav_name : String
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
  self.preference_labels()
  self.speech_labels()
  let l = self.locale
  text("importText", l.pick("导入歌词", "歌詞を開く", "Open LRC"))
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
  title("detach", l.pick("移除音频", "音声を外す", "Remove audio"))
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
  title(
    "load",
    l.pick(
      "载入 16 位 PCM WAV", "16 ビット PCM WAV を開く", "Load a 16-bit PCM WAV",
    ),
  )
  title("prev", l.pick("上一行", "前の行", "Previous line"))
  title("next", l.pick("下一行", "次の行", "Next line"))
  title("seek", l.pick("定位", "再生位置", "Seek"))
  title("close", l.pick("关闭", "閉じる", "Close"))
  text(
    "rawTitle",
    l.pick("编辑 LRC 歌词", "LRC 歌詞の編集", "Edit LRC lyrics"),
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
  if self.wav is Some(_) {
    text(
      "mode",
      l.pick("音频试听", "音声プレビュー", "Audio preview"),
    )
    text("wavName", self.wav_name)
  } else {
    text(
      "mode",
      l.pick("静音预览", "無音プレビュー", "Silent preview"),
    )
    text("wavName", l.pick("载入 WAV", "WAV を開く", "Open WAV"))
  }
  self.timeline_labels()
  self.stems_labels()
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
}

///|
fn Studio::editor(self : Studio) -> Unit {
  let v = self.view
  let cue = v.song.cues[v.row]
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
      "按 T 逐个打点，也可载入 WAV 估算或在“编辑文本”中添加逐字标签。",
      "T キーで時刻を打ち込むか、WAV から推定するか、歌詞を直接編集できます。",
      "Press T to tap each beat, load a WAV to estimate timing, or add timestamps in Edit text.",
    )
    out.write_string("<span class=\"plain\">\{plain}</span>")
  } else {
    for i, mark in cue.marks {
      let length = cue.unit_end(i) - mark.start_ms
      out.write_string(
        "<button class=\"piece\" data-i=\"\{i}\"><span>\{escape_text(mark.text)}</span><small>\{length} ms</small></button>",
      )
    }
  }
  markup("units", out.to_string())
  self.display_times()
}

///|
fn caption(cue : @timeline.Cue, ms : Int32) -> String {
  if cue.marks.is_empty() {
    return escape_text(cue.text)
  }
  let out = StringBuilder()
  for i, mark in cue.marks {
    let dt = (ms - mark.start_ms).max(0)
    let pct = (100.0 *
      dt.to_double() /
      (cue.unit_end(i) - mark.start_ms).to_double())
      .min(100.0)
      .to_int()
    out.write_string(
      "<span class=\"sweep\" style=\"--fill:\{pct}%\">\{escape_text(mark.text)}</span>",
    )
  }
  out.to_string()
}

///|
fn Studio::position(self : Studio, ms : Int32, follow~ : Bool) -> Unit {
  let t = ms.max(0).min(self.duration)
  let v = self.view
  let active = []
  let mut row = -1
  for i, cue in v.song.cues {
    if cue.start_ms > t {
      break
    }
    if t < cue.end_ms {
      if row < 0 || i == v.row {
        row = i
      }
      let line = caption(cue, t)
      let guide = self.guides[i]
      active.push(
        if guide.is_empty() {
          line
        } else {
          "<span class=\"guide\">\{escape_text(guide)}</span>\{line}"
        },
      )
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
  markup("captions", active.join("<br>"))
  text("current", clock(t))
  progress(t, self.duration)
  self.cursor()
}

///|
fn Studio::redraw(self : Studio) -> Unit {
  let v = self.view
  let s = self.settings
  self.guides = v.song.cues.map(c => {
    @ass.pronunciation(c.text, s.guide, self.dictionary)
  })
  attr(
    "captions",
    "style",
    "--base:\{s.base};--accent:\{s.accent};--scale:\{s.size.to_double()/72.0}",
  )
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
    out.write_string(
      "<button class=\"line\" data-i=\"\{i}\"><span class=\"time\">\{clock(cue.start_ms)}</span><span class=\"word\">\{escape_text(cue.text)}</span></button>",
    )
  }
  markup("lines", out.to_string())
  self.duration = match self.wav {
    Some(audio) => audio.duration_ms
    None => duration
  }
  text("duration", clock(self.duration))
  self.labels()
  self.editor()
  self.position(v.ms, follow=false)
}
