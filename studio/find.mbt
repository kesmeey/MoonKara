///|
fn Studio::find_labels(self : Studio) -> Unit {
  let l = self.locale
  let heading = l.pick("查找与替换", "検索と置換", "Find and replace")
  title("findOpen", heading)
  title("findClose", l.pick("关闭", "閉じる", "Close"))
  text("findTitle", heading)
  text("findLabel", l.pick("查找", "検索", "Find"))
  text("replacementLabel", l.pick("替换为", "置換後", "Replace with"))
  text(
    "lineOnlyLabel",
    l.pick("仅选中行", "選択行のみ", "Selected line only"),
  )
  text("findApply", l.pick("应用替换", "置換を適用", "Apply changes"))
}

///|
fn Studio::find_changes(self : Studio, commit : Bool) -> Unit {
  let v = self.view
  let key = value("query")
  let replacement = value("replacement")
  let row = if checked("lineOnly") { v.row } else { -1 }
  let l = self.locale
  disable("findApply", true)
  text("findStats", "")
  markup("findChanges", "")
  text(
    "findHelp",
    l.pick(
      "仅修改当前轨的歌词文字。替换内容留空可删除匹配项。保留所有打点，可一次撤销。",
      "選択中のトラックの歌詞だけを変更します。置換後が空欄なら削除します。時刻は維持され、一度で元に戻せます。",
      "Changes only the current track. Leave replacement blank to delete matches. Timings stay intact. Undo restores the entire edit.",
    ),
  )
  if key.is_empty() {
    return
  }
  let (song, count) = match v.song.replace_text(key, replacement, row~) {
    Ok(data) => data
    Err(code) => {
      text(
        "findHelp",
        match code {
          "boundary" =>
            l.pick(
              "替换不能清空整行或打点。跨多个打点时，请保持替换前后字数相同。",
              "空の行や区間は作れません。複数の区間をまたぐ場合は同じ文字数で置換してください。",
              "Keep each line and timed unit nonempty. Use equal character counts across timed units.",
            )
          "size" =>
            l.pick(
              "替换结果过长，请缩小范围。", "結果が長すぎます。範囲を狭めてください。",
              "The result is too long. Narrow the scope.",
            )
          _ =>
            l.pick(
              "替换会破坏歌词格式，请修改内容。", "置換後の歌詞形式が無効です。",
              "The replacement would break the lyric format.",
            )
        },
      )
      return
    }
  }
  let changes = StringBuilder()
  let mut rows = 0
  for i, cue in song.cues {
    let before = v.song.cues[i].text
    if before == cue.text {
      continue
    }
    rows += 1
    if rows <= 30 {
      changes.write_string(
        "<div><small>\{i+1} · \{clock(cue.start_ms)}</small><del>\{escape_text(before)}</del><ins>\{escape_text(cue.text)}</ins></div>",
      )
    }
  }
  text(
    "findStats",
    l.pick(
      "\{count} 处 · \{rows} 行更改",
      "\{count} 件 · \{rows} 行を変更",
      "\{count} matches · \{rows} lines changed",
    ),
  )
  guard rows > 0 else { return }
  if rows > 30 {
    changes.write_string(
      "<small>" +
      l.pick(
        "仅预览前 30 行", "最初の 30 行を表示", "Showing the first 30 lines",
      ) +
      "</small>",
    )
  }
  markup("findChanges", changes.to_string())
  disable("findApply", false)
  if commit {
    self.replace({ ..v, song, })
    tool_panel("findPanel", false)
    notify(
      l.pick(
        "已替换 \{count} 处，时间不变。",
        "\{count} 件を置換しました。時刻は変わりません。",
        "Replaced \{count} matches. Timings are unchanged.",
      ),
    )
  }
}

///|
fn Studio::wire_find(self : Studio) -> Unit {
  on("findOpen", "click", fn() {
    self.pause()
    self.find_changes(false)
    tool_panel("findPanel", true)
    anchor_focus("query")
  })
  on("findClose", "click", fn() { tool_panel("findPanel", false) })
  for id in ["query", "replacement", "lineOnly"] {
    on(id, "input", fn() { self.find_changes(false) })
  }
  on("findApply", "click", fn() { self.find_changes(true) })
}
