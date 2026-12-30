///|
fn Studio::edition_labels(self : Studio) -> Unit {
  let l = self.locale
  text(
    "editionRun",
    l.pick("跨版本匹配", "別テイクと照合", "Match another version"),
  )
  text(
    "editionLocal",
    l.pick("查缺词与停顿", "歌詞の抜けと間", "Gaps & pauses"),
  )
  text("editionReview", l.pick("查看结果", "結果を開く", "Review"))
  text(
    "editionHint",
    l.pick(
      "跨版本匹配用 NextFire 扫描整段原声。", "別テイクは NextFire で原音全体を解析。",
      "Version matching scans the entire mix with NextFire.",
    ),
  )
  text(
    "editionTitle",
    l.pick(
      "版本与分句", "テイクと歌詞の区切り", "Version & phrasing",
    ),
  )
  text(
    "editionSave",
    l.pick("导出报告", "レポート保存", "Save report"),
  )
  text("editionStop", l.pick("停止", "停止", "Stop"))
  title("editionClose", l.pick("返回现场", "戻る", "Back to Live"))
}

///|
fn Studio::edition_show(self : Studio) -> Unit {
  guard self.live.edition is Some(desk) else { return }
  live_stop()
  if !desk.full && desk.cuts.is_empty() && !desk.problem {
    desk.tab = "gaps"
  }
  self.edition_render(true)
  tool_panel("editionDialog", true)
}

///|
fn edition_item(
  html : StringBuilder,
  index : Int32,
  label : String,
  info : String,
  selected : Bool?,
) -> Unit {
  let id = index.to_string()
  html.write_string("<article>")
  if selected is Some(yes) {
    let state = if yes { " checked" } else { "" }
    html.write_string(
      "<input id=\"ed-\{id}\" type=\"checkbox\" data-select=\"\{id}\"\{state}>",
    )
  }
  html.write_string(
    "<label for=\"ed-\{id}\">\{label}<small>\{info}</small></label><button data-listen=\"\{id}\">▶</button></article>",
  )
}

///|
fn Studio::edition_render(self : Studio, reset : Bool) -> Unit {
  guard self.live.edition is Some(d) else { return }
  let l = self.locale
  let html = StringBuilder()
  let moves = d.choices.count_if(p => !p.reprise)
  let copies = d.choices.length() - moves
  let count = d.chosen.count_if(v => v)
  let split = d.split.count_if(v => v)
  let ready = d.result() is Some(_)
  if d.tab == "gaps" && ready {
    d.refresh_gaps()
  }
  let n = d.base.song.cues.length()
  text(
    "editionSummary",
    l.pick(
      "原轨 \{n} 行 · 已选 \{count} 处匹配、\{split} 处拆分",
      "元の歌詞 \{n} 行 · 選択中の候補 \{count} 件・分割 \{split} 件",
      "\{n} source lines · \{count} matches and \{split} splits selected",
    ),
  )
  for
    (id, tab, name, total) in [
      (
        "editionMoves",
        "moves",
        l.pick("重定位", "時刻修正", "Move"),
        moves,
      ),
      (
        "editionRepeats",
        "copies",
        l.pick("重复唱段", "繰り返し", "Reprises"),
        copies,
      ),
      (
        "editionCuts",
        "cuts",
        l.pick("停顿拆句", "分割", "Pauses"),
        d.cuts.length(),
      ),
      (
        "editionGaps",
        "gaps",
        l.pick("疑似缺词", "歌詞の抜け", "Gaps"),
        if d.stale {
          -1
        } else {
          d.gaps.length()
        },
      ),
    ] {
    attr(id, "aria-pressed", (d.tab == tab).to_string())
    text(id, if total >= 0 { name + " · " + total.to_string() } else { name })
    hide(id, !d.full && (tab == "moves" || tab == "copies"))
    disable(id, (tab == "gaps" || tab == "cuts") && d.problem)
  }
  let mut all = true
  let help = match d.tab {
    "moves" | "copies" => {
      let copy = d.tab == "copies"
      for i, p in d.choices {
        if p.reprise != copy {
          continue
        }
        if !d.chosen[i] {
          all = false
        }
        let c = d.base.song.cues[p.row]
        let label = "<b>\{p.row+1}</b>　" + escape_text(c.text)
        let range = clock(p.cue.marks[0].start_ms) +
          " – " +
          clock(p.cue.end_ms)
        let prior = (if p.partial_reading {
            l.pick(
              "部分读音缺失 · ", "読み不足 · ", "Missing readings · ",
            )
          } else {
            ""
          }) +
          (if copy { "" } else { clock(c.start_ms) + " → " })
        edition_item(
          html,
          i,
          label,
          prior + range + " · \{p.score}/100",
          Some(d.chosen[i]),
        )
      }
      if copy {
        l.pick(
          "复用原词，按此处歌声重新打点。勾选后将插入新行。",
          "同じ歌詞を新たな歌声に合わせて挿入します。", "Insert copies of existing lyrics with fresh timings for each performance.",
        )
      } else {
        for i, c in d.base.song.cues {
          if !d.choices.any(p => !p.reprise && p.row == i) {
            let why = if d.base.notes.locked.contains(i) {
              l.pick("已锁定", "ロック", "Locked")
            } else if !c.marks.is_empty() && !self.can_retry(i) && !d.redo {
              l.pick("已保留", "維持", "Kept")
            } else {
              l.pick("未匹配", "未照合", "Unmatched")
            }
            html.write_string(
              "<article><small>\{i+1} · \{why}　\{escape_text(c.text)}</small></article>",
            )
          }
        }
        l.pick(
          "原标签 → 新起唱点。分数只辅助复听。改选将重算拆句建议。",
          "元の時刻 → 新たな歌い出し。選択を変えると分割候補を再計算します。",
          "Old anchor → new onset. Scores guide review. Changing matches resets split selections.",
        )
      }
    }
    "cuts" => {
      for i, p in d.cuts {
        if !d.split[i] {
          all = false
        }
        let s = d.projected.song.cues[p.row].text
        let label = escape_text(s[:p.at].to_owned()) +
          " <b>／</b> " +
          escape_text(s[p.at:].to_owned())
        edition_item(
          html,
          i,
          label,
          clock(p.left_end_ms) +
          " – " +
          clock(p.right_start_ms) +
          " · \{p.gap_ms} ms",
          Some(d.split[i]),
        )
      }
      l.pick(
        "按当前已选时间检测。斜线表示换行位置。", "選択した時刻から休止を検出。／ は分割位置です。",
        "Based on selected timings. The slash marks the proposed break.",
      )
    }
    _ => {
      for i, g in d.gaps {
        edition_item(
          html,
          i,
          clock(g.start_ms) + " – " + clock(g.end_ms),
          "\{g.score}/100",
          None,
        )
      }
      l.pick(
        "已选歌词之外的疑似歌声。可能含和声或观众声，请复听。不会自动补写歌词。",
        "歌詞のない部分の歌声候補です。コーラスや歓声の可能性があります。歌詞は追加しません。",
        "Possible singing outside selected lyrics. Backing voices or crowds may trigger hints. No lyrics are added.",
      )
    }
  }
  text("editionExplain", help)
  hide(
    "editionToggle",
    d.tab == "gaps" ||
    (d.tab == "cuts" && d.cuts.is_empty()) ||
    (d.tab == "moves" && moves == 0) ||
    (d.tab == "copies" && copies == 0),
  )
  text(
    "editionToggle",
    if all {
      l.pick("全不选", "解除", "Clear")
    } else {
      l.pick("全选", "すべて", "Select all")
    },
  )
  let body = html.to_string()
  edition_list(
    if body.is_empty() {
      l.pick("没有可用建议", "候補なし", "No suggestions")
    } else {
      body
    },
    reset,
  )
  disable("editionSave", !ready)
  disable("editionApply", !ready || count + split == 0)
  text(
    "editionApply",
    l.pick("应用所选", "選択を反映", "Apply selection"),
  )
  text(
    "editionStatus",
    if ready {
      l.pick(
        "应用后可整批撤销", "一括で元に戻せます", "Undo restores the previous track",
      )
    } else {
      l.pick(
        "所选时间有冲突。请取消重叠项或检查时间锁。", "時間が重複しています。選択とロックを確認してください。",
        "Conflicting times. Deselect overlaps or check locks.",
      )
    },
  )
}

///|
fn Studio::edition_change(self : Studio, i : Int32) -> Unit {
  guard self.live.edition is Some(d) && d.tab != "gaps" else { return }
  if d.tab == "cuts" {
    let on = if i < 0 { d.split.contains(false) } else { !d.split[i] }
    for j in 0..<d.split.length() {
      if j == i || i < 0 {
        d.split[j] = on
      }
    }
    d.stale = true
  } else {
    let copy = d.tab == "copies"
    let mut on = false
    for j, c in d.choices {
      if (i == j || i < 0) && c.reprise == copy && !d.chosen[j] {
        on = true
      }
    }
    for j, c in d.choices {
      if (i == j || i < 0) && c.reprise == copy {
        d.chosen[j] = on
      }
    }
    d.recalculate()
  }
  self.edition_render(false)
}

///|
fn Studio::edition_listen(self : Studio, i : Int32) -> Unit {
  guard self.live.edition is Some(d) else { return }
  let (a, b) = match d.tab {
    "cuts" => {
      let c = d.cuts[i]
      (c.left_end_ms - 1200, c.right_start_ms + 1200)
    }
    "gaps" => {
      let g = d.gaps[i]
      (g.start_ms, g.end_ms)
    }
    _ => {
      let p = d.choices[i]
      (p.cue.start_ms, p.cue.end_ms)
    }
  }
  live_stop()
  live_preview(
    self.live.mix.unwrap_or(d.signal),
    (a - 200).max(0),
    b + 200,
    live_stop,
  )
}

///|
fn Studio::wire_edition(self : Studio) -> Unit {
  on("editionRun", "click", fn() { self.edition_start(true) })
  on("editionLocal", "click", fn() { self.edition_start(false) })
  on("editionReview", "click", fn() { self.edition_show() })
  on("editionClose", "click", fn() { tool_panel("editionDialog", false) })
  on("editionDialog", "close", live_stop)
  on("editionStop", "click", live_stop)
  on("editionApply", "click", fn() { self.edition_apply() })
  on("editionSave", "click", fn() {
    if self.live.edition is Some(d) {
      d.save_report()
      self.edition_render(false)
    }
  })
  on("editionToggle", "click", fn() { self.edition_change(-1) })
  for
    (id, tab) in [
      ("editionMoves", "moves"),
      ("editionRepeats", "copies"),
      ("editionCuts", "cuts"),
      ("editionGaps", "gaps"),
    ] {
    on(id, "click", fn() {
      if self.live.edition is Some(d) {
        d.tab = tab
        self.edition_render(true)
      }
    })
  }
  edition_wire(i => self.edition_change(i), i => self.edition_listen(i))
}

///|
extern "js" fn edition_list(body : String, reset : Bool) -> Unit =
  #| (body,reset)=>{const el=document.getElementById("editionList"),y=el.scrollTop;el.innerHTML=body;el.scrollTop=reset?0:y}

///|
extern "js" fn edition_wire(
  change : (Int32) -> Unit,
  listen : (Int32) -> Unit,
) -> Unit =
  #| (change,listen)=>{
  #|   const el=document.getElementById("editionList");
  #|   el.onchange=e=>{if(e.target.matches("input[data-select]"))change(Number(e.target.dataset.select))};
  #|   el.onclick=e=>{const b=e.target.closest("button[data-listen]");if(b)listen(Number(b.dataset.listen))};
  #| }
