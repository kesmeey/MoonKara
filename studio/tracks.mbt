///|
extern "js" fn tool_panel(id : String, open : Bool) -> Unit =
  #| (id,open) => {
  #|   const panel = document.getElementById(id);
  #|   if (open) { panel.showModal(); panel.scrollTop=0; }
  #|   else panel.close();
  #| }

///|
extern "js" fn panel_open(id : String) -> Bool =
  #| id => document.getElementById(id).open

///|
extern "js" fn selected_index(id : String) -> Int32 =
  #| id => document.getElementById(id).selectedIndex

///|
fn role_name(l : @ui.Locale, role : String) -> String {
  match role {
    "translation" => l.pick("译文", "訳詞", "Translation")
    "harmony" => l.pick("和声", "ハモリ", "Harmony")
    "duet" => l.pick("对唱", "デュエット", "Duet")
    _ => l.pick("原文", "原詞", "Lead")
  }
}

///|
fn Studio::track_labels(self : Studio) -> Unit {
  let l = self.locale
  self.track_layout()
  self.part_labels()
  title(
    "trackSelect",
    l.pick(
      "选择编辑轨道", "編集トラックを選択", "Choose the track to edit",
    ),
  )
  text("trackButton", l.pick("管理轨道", "トラック管理", "Tracks"))
  title(
    "trackOpen",
    l.pick(
      "添加或管理歌词轨道", "トラックの追加・管理", "Add or manage tracks",
    ),
  )
  title("trackClose", l.pick("关闭", "閉じる", "Close"))
  text(
    "trackHeading",
    l.pick("管理歌词轨道", "歌詞トラックの管理", "Lyric tracks"),
  )
  text(
    "trackHint",
    l.pick(
      "各轨共用音视频，可独立校准时间和样式。ASS 导出所有可见轨，LRC 仅导出当前轨。",
      "音源・動画を共有し、各トラックの時刻と書式を個別に調整できます。ASS は表示中の全トラック、LRC は選択中のトラックを書き出します。",
      "Tracks share media and keep their own timing and styles. ASS includes all visible tracks. LRC exports the selected track.",
    ),
  )
  text(
    "trackNew",
    l.pick("添加轨道", "トラックを追加", "Add a track"),
  )
  text(
    "trackRead",
    l.pick("打开文件", "ファイルを開く", "Open file"),
  )
  text(
    "trackCopy",
    l.pick("复制当前轨", "選択中を複製", "Duplicate current"),
  )
  text("trackAdd", l.pick("添加", "追加", "Add"))
  for
    (id, role) in [
      ("roleMain", "main"),
      ("roleTranslation", "translation"),
      ("roleHarmony", "harmony"),
      ("roleDuet", "duet"),
    ] {
    text(id, role_name(l, role))
  }
  title("newRole", l.pick("轨道类型", "種類", "Track type"))
  let name = l.pick(
    "轨道名（选填）", "トラック名（任意）", "Track name (optional)",
  )
  title("newName", name)
  attr("newName", "placeholder", name)
  let prompt = l.pick(
    "粘贴 LRC 或每行一句的歌词", "LRC または 1 行 1 フレーズの歌詞",
    "Paste LRC or one phrase per line",
  )
  title("newText", prompt)
  attr("newText", "placeholder", prompt)
  let count = self.view.song.cues.length()
  text(
    "trackHelp",
    l.pick(
      "不带时间的歌词需有 \{count} 行，沿用当前轨各句的演唱起止时间。带时间的 LRC 可独立分行。",
      "時刻なしの歌詞は \{count} 行で入力すると、現在の各フレーズの開始・終了時刻を引き継ぎます。LRC の行数は自由です。",
      "Use \{count} untimed lines to inherit the current phrases’ start and end times, or use LRC with independent timing.",
    ),
  )
  title(
    "lrc",
    l.pick(
      "导出当前歌词轨", "選択したトラックを書き出す", "Export the current track",
    ),
  )
  title(
    "ass",
    l.pick(
      "导出所有可见轨道", "表示中のトラックを書き出す", "Export all visible tracks",
    ),
  )
}

///|
fn Studio::track_list(self : Studio) -> Unit {
  let l = self.locale
  let m = self.mixer
  let n = m.slots.length()
  self.part_refresh()
  let list = StringBuilder()
  let visible = m.slots.count_if(s => s.track.visible)
  let taken : Map[Int32, Bool] = Map([])
  let mut collision = false
  for i, slot in m.slots {
    let t = slot.track
    let pos = t.session.settings.anchor
    if t.visible {
      if taken.contains(pos) {
        collision = true
      }
      taken[pos] = true
    }
    let name = escape_text(t.session.name)
    let label = "\{i+1} · " +
      role_name(l, t.role) +
      " · " +
      anchor_name(l, pos)
    let action = if t.visible {
      l.pick("隐藏", "隠す", "Hide")
    } else {
      l.pick("显示", "表示", "Show")
    }
    let lock = if t.visible && visible == 1 { " disabled" } else { "" }
    let selected = if i == m.active { " aria-current=\"true\"" } else { "" }
    let remove = l.pick("删除", "削除", "Remove")
    let protect = if n == 1 { " disabled" } else { "" }
    list.write_string(
      "<div class=\"trackRow\"><button class=\"trackPick\" data-i=\"\{i}\" \{selected}><strong>\{name}</strong><small>\{label}</small></button><button class=\"sub\" data-i=\"\{i+4}\"\{lock}>\{action}</button><button class=\"sub danger\" data-i=\"\{i+8}\"\{protect}>\{remove}</button></div>",
    )
  }
  markup("trackList", list.to_string())
  hide("trackWarning", !collision)
  text(
    "trackWarning",
    l.pick(
      "部分轨道位置相同，可能重叠。请在预览区调整字幕位置。",
      "同じ位置の字幕が重なる場合があります。プレビューで位置を調整してください。",
      "Some tracks share a position. Use the preview grid to avoid overlapping text.",
    ),
  )
  for
    id in [
      "trackAdd", "trackCopy", "trackRead", "newName", "newRole", "newText",
    ] {
    disable(id, n >= 4)
  }
  text(
    "trackError",
    if n >= 4 {
      l.pick(
        "已达到 4 条轨道上限。", "最大 4 トラックです。", "All four tracks are in use.",
      )
    } else {
      ""
    },
  )
}

///|
fn Studio::wire_tracks(self : Studio) -> Unit {
  self.wire_parts()
  on("trackSelect", "change", fn() {
    self.switch_track(selected_index("trackSelect"))
  })
  on("trackOpen", "click", fn() {
    self.pause()
    self.keep_track()
    self.track_list()
    tool_panel("trackPanel", true)
  })
  on("trackClose", "click", fn() { tool_panel("trackPanel", false) })
  on_index("trackList", fn(action) {
    let i = action % 4
    let m = self.mixer
    guard m.slots.get(i) is Some(slot) else { return }
    if action < 4 {
      self.switch_track(i)
      tool_panel("trackPanel", false)
    } else if action < 8 {
      if slot.track.visible && m.slots.count_if(s => s.track.visible) <= 1 {
        return
      }
      slot.track = { ..slot.track, visible: !slot.track.visible, }
      self.redraw()
      self.track_list()
    } else {
      self.remove_track(i)
    }
  })
  on("trackRead", "click", fn() {
    let epoch = self.mixer.epoch
    let error = fn() {
      text(
        "trackError",
        self.locale.pick(
          "请选择 UTF-8 歌词文件。", "UTF-8 の歌詞を選択してください。",
          "Choose a UTF-8 lyrics file.",
        ),
      )
    }
    pick_file(
      "trackFile",
      fn(name, data) {
        if self.mixer.epoch != epoch || !panel_open("trackPanel") {
          return
        }
        let lyrics = @utf8.decode(data) catch {
          _ => {
            error()
            return
          }
        }
        if lyrics.length() > 262144 {
          text(
            "trackError",
            self.locale.pick(
              "歌词过长。", "歌詞が長すぎます。", "Lyrics are too long.",
            ),
          )
          return
        }
        text("trackError", "")
        set_value("newText", lyrics)
        set_value("newName", name)
      },
      error,
    )
  })
  on("trackCopy", "click", fn() { self.add_track(true) })
  on("trackAdd", "click", fn() { self.add_track(false) })
}
