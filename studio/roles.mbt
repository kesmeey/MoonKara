///|
/// A source is attached to a slot, not a track index or exported session.
/// Editing a part does not change the shared mix used for video playback.
priv struct PartAudio {
  name : String
  data : Bytes
  envelope : @audio.Envelope
}

///|
fn Studio::part_wav(self : Studio) -> Bytes? {
  match self.mixer.current().part_audio {
    Some(stem) => Some(stem.data)
    None => self.raw_wav
  }
}

///|
fn Studio::part_levels(self : Studio) -> @audio.Envelope? {
  match self.mixer.current().part_audio {
    Some(stem) => Some(stem.envelope)
    None => self.wav
  }
}

///|
fn Studio::part_duration(self : Studio) -> Int32 {
  match self.mixer.current().part_audio {
    Some(stem) => stem.envelope.duration_ms.min(self.duration)
    None => self.duration
  }
}

///|
fn Studio::part_name(self : Studio) -> String {
  match self.mixer.current().part_audio {
    Some(stem) => stem.name
    None => self.wav_name
  }
}

///|
extern "js" fn part_select() -> FixedArray[Int32] =
  #| () => Array.from(document.querySelectorAll('#partRows input:checked:not(:disabled)'),e=>Number(e.value))

///|
extern "js" fn part_more(open : Bool) -> Unit =
  #| open => { document.getElementById('partTools').open=open; }

///|
fn Studio::part_labels(self : Studio) -> Unit {
  let l = self.locale
  text(
    "partHeading",
    l.pick("主唱与应答", "主旋律と応答", "Lead and response"),
  )
  text(
    "partModeLabel",
    l.pick("应答来源", "応答の入力", "Response source"),
  )
  text("partLines", l.pick("选中整行", "行を選択", "Selected lines"))
  text(
    "partInline",
    l.pick(
      "拆分句内应答", "行内の応答を分割", "Split within lines",
    ),
  )
  text(
    "partPaste",
    l.pick(
      "粘贴应答 LRC", "応答 LRC を貼り付け", "Paste response LRC",
    ),
  )
  text("partAuto", l.pick("识别括号", "括弧を検出", "Detect brackets"))
  text(
    "partBind",
    l.pick("绑定声部 WAV", "声部 WAV を設定", "Assign part WAV"),
  )
  text("partClear", l.pick("解除", "解除", "Clear"))
  text(
    "partAlign",
    l.pick("对齐当前轨", "このトラックを同期", "Align this track"),
  )
  text(
    "partMediaHint",
    l.pick(
      "可为每条轨道绑定同一起点的 16 位 PCM WAV，供试听和声学对齐使用。主播放器仍用原音。更换媒体或重开项目后需重新绑定。",
      "各トラックで先頭を揃えた 16 bit PCM WAV を試聴・同期に使えます。通常の再生は原音です。音源の変更時や再読込時に設定は解除されます。",
      "Assign a synchronized 16-bit PCM WAV to each part for auditioning and alignment. Playback uses the mix. Reloading the project or changing media clears assignments.",
    ),
  )
  title(
    "partLrc",
    l.pick(
      "带时间的应答歌词", "時刻付きの応答歌詞", "Timed response lyrics",
    ),
  )
  attr("partLrc", "placeholder", "[00:06.500]そうだね\n[00:08.000]")
  attr(
    "partRows",
    "aria-label",
    l.pick("选择应答行", "応答の行を選択", "Select response lines"),
  )
}

///|
fn Studio::part_controls(self : Studio) -> Unit {
  let l = self.locale
  let mode = value("partMode")
  let paste = mode == "paste"
  let n = part_select().length()
  let capacity = self.mixer.slots.length() <= (if paste { 3 } else { 2 })
  hide("partLrc", !paste)
  hide("partRows", paste)
  hide("partAuto", paste)
  text(
    "partHelp",
    if paste {
      l.pick(
        "应答时间可与主唱重叠。当前轨不变，新增一条应答轨。",
        "主旋律と重なる時刻も指定できます。現在のトラックはそのままで、応答を追加します。",
        "Response timings can overlap the lead. Add a response track without editing the current one.",
      )
    } else {
      let hint = if mode == "inline" {
        l.pick(
          "粉色部分为应答。优先取句末括号，否则从第一个空格拆分。",
          "ピンクの部分は応答です。末尾の括弧または最初の空白で分けます。",
          "Pink marks the response. Split at trailing brackets or the first space.",
        )
      } else {
        l.pick(
          "勾选应答行，未选的行留给主唱。", "応答の行を選択します。残りは主旋律です。",
          "Check the response lines. Leave at least one line for the lead.",
        )
      }
      hint +
      l.pick(
        "原轨将隐藏保留，另建两条可单独对齐的轨道。", "元のトラックを非表示で残し、同期可能な 2 トラックを作成します。",
        " Keep the original hidden and create two independently timed tracks.",
      )
    },
  )
  text(
    "partCount",
    if paste {
      ""
    } else {
      l.pick("已选 \{n} 行", "\{n} 行選択中", "\{n} selected")
    },
  )
  text(
    "partCreate",
    if paste {
      l.pick("添加应答", "応答を追加", "Add response")
    } else {
      l.pick("拆为两轨", "2 トラックに分割", "Split into tracks")
    },
  )
  disable(
    "partCreate",
    !capacity ||
    (if paste { value("partLrc").trim().is_empty() } else { n == 0 }),
  )
  text(
    "partError",
    if capacity {
      ""
    } else {
      l.pick(
        "轨道数上限为 4。拆分需两个空位，粘贴需一个。", "最大 4 トラックです。分割には 2 枠、貼り付けには 1 枠が必要です。",
        "Four tracks maximum. Splitting needs two free slots, pasting needs one.",
      )
    },
  )
}

///|
fn Studio::part_rows(self : Studio, detect~ : Bool = false) -> Unit {
  let rows = StringBuilder()
  let partial = value("partMode") == "inline"
  if value("partMode") != "paste" {
    for i, cue in self.view.song.cues {
      let at = @moonkara.response_boundary(cue.text)
      let locked = self.view.notes.locked.contains(i)
      let blocked = partial && (at is None || locked)
      let selected = if detect {
        @moonkara.response_boundary(cue.text, space=false) is Some(_)
      } else {
        i == self.view.row
      }
      let state = if blocked {
        " disabled"
      } else if selected {
        " checked"
      } else {
        ""
      }
      let mark = if locked { " ◆" } else { "" }
      let sample = if partial && at is Some(k) {
        escape_text(cue.text[:k].to_owned()) +
        "<b>" +
        escape_text(cue.text[k:].to_owned()) +
        "</b>"
      } else {
        escape_text(cue.text)
      }
      rows.write_string(
        "<label><input type=\"checkbox\" value=\"\{i}\"\{state}><time>\{i+1} · \{clock(cue.start_ms)}\{mark}</time><span>\{sample}</span></label>",
      )
    }
  }
  markup("partRows", rows.to_string())
  self.part_controls()
}

///|
fn Studio::part_error(self : Studio, reason : String) -> Unit {
  let l = self.locale
  text(
    "partError",
    match reason {
      "empty_part" =>
        l.pick(
          "主唱和应答都需至少一行。", "各トラックに 1 行以上必要です。",
          "Each part needs at least one line.",
        )
      "boundary" =>
        l.pick(
          "无法在此处保留打点或读音。请选择整行或粘贴应答 LRC。",
          "時刻や読みを保持できません。行全体を選ぶか、応答 LRC を貼り付けてください。",
          "A timing or reading crosses the cut. Select whole lines or paste response LRC.",
        )
      "locked" =>
        l.pick(
          "请先解锁要拆分的行。", "分割する行のロックを解除してください。",
          "Unlock the lines before splitting them.",
        )
      "no_split" =>
        l.pick(
          "未找到句末括号或空格。", "末尾の括弧または空白が見つかりません。",
          "No trailing brackets or space found.",
        )
      _ =>
        l.pick(
          "无法保留原时间，请检查选区与截止标签。", "選択範囲と終了タグを確認してください。",
          "Check the selected lines and stop markers.",
        )
    },
  )
}

///|
fn part_session(
  original : @workspace.Session,
  part : @moonkara.VoicePart,
  name : String,
  settings : @ass.Style,
) -> @workspace.Session {
  {
    ..original,
    name,
    song: part.song,
    notes: part.notes,
    evidence: { weak: part.weak, estimated: part.estimated, },
    plain: "",
    settings,
    row: 0,
    unit: 0,
  }
}

///|
fn Studio::part_create(self : Studio) -> Unit {
  let m = self.mixer
  let l = self.locale
  let mode = value("partMode")
  let paste = mode == "paste"
  guard m.slots.length() <= (if paste { 3 } else { 2 }) else { return }
  self.keep_track()
  let original = self.active_session()
  let reply_name = l.pick("应答", "応答", "Response")
  let response_style = self.default_track_style(
    if original.settings.accent == "#FFADCD" {
      "duet"
    } else {
      "harmony"
    },
  )
  let (lead, reply) = if paste {
    guard @moonkara.from_lrc(value("partLrc")) is Ok(song) else {
      text(
        "partError",
        l.pick(
          "请粘贴有效的带时间标签的应答 LRC。", "時刻タグ付きの応答 LRC を貼り付けてください。",
          "Paste valid response LRC with time tags.",
        ),
      )
      return
    }
    let s : @workspace.Session = {
      ..original,
      song,
      name: reply_name,
      plain: "",
      notes: @reading.empty_notes(),
      evidence: @workspace.no_evidence(),
      settings: response_style,
      row: 0,
      unit: 0,
    }
    (None, s)
  } else {
    let selected = part_select()
    guard !selected.is_empty() else { return }
    match
      original.song.split_responses(
        Array::makei(selected.length(), i => selected[i]),
        notes=original.notes,
        weak=original.evidence.weak,
        estimated=original.evidence.estimated,
        inline=mode == "inline",
      ) {
      Err(code) => {
        self.part_error(code)
        return
      }
      Ok((a, b)) =>
        (
          Some(
            part_session(
              original,
              a,
              l.pick("主唱", "主旋律", "Lead"),
              original.settings,
            ),
          ),
          part_session(original, b, reply_name, response_style),
        )
    }
  }
  if lead is Some(s) {
    let source = m.current()
    let main = new_slot({ session: s, role: "main", visible: true, })
    main.part_audio = source.part_audio
    source.track = { ..source.track, visible: false, }
    m.slots.push(main)
  }
  m.slots.push(new_slot({ session: reply, role: "harmony", visible: true, }))
  self.switch_track(m.slots.length() - 1)
  set_value("partLrc", "")
  tool_panel("trackPanel", false)
  self.choose(0)
  notify(
    l.pick(
      "已切换到应答轨。切换轨道可分别校准，导出 ASS 会显示两轨。",
      "応答トラックに切り替えました。各トラックを個別に同期できます。ASS には両方を出力します。",
      "Response selected. Switch tracks to time each part. ASS includes both.",
    ),
  )
}
