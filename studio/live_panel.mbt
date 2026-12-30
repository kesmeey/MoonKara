///|
fn Studio::live_labels(self : Studio) -> Unit {
  let l = self.locale
  self.edition_labels()
  text("liveText", l.pick("现场", "ライブ", "Live"))
  title(
    "liveOpen",
    l.pick("Live 现场模式", "ライブモード", "Live mode"),
  )
  text(
    "liveTitle",
    l.pick("现场模式", "ライブモード", "Concert timing"),
  )
  title(
    "liveClose",
    l.pick("关闭并停止", "閉じて中止", "Close and stop"),
  )
  text("liveMixLabel", "A · " + l.pick("现场原声", "原音", "Live mix"))
  text(
    "liveVoiceLabel",
    "B · " + l.pick("独立人声", "ボーカル", "Isolated vocals"),
  )
  text("liveSeparate", l.pick("分离人声", "分離する", "Separate"))
  text(
    "liveLoadVoice",
    l.pick("导入人声 WAV", "歌声 WAV", "Load vocal WAV"),
  )
  text(
    "liveStrengthLabel",
    l.pick("混响抑制", "残響抑制", "Reduce reverb"),
  )
  text(
    "liveVoicePlay",
    l.pick("试听人声", "歌声を試聴", "Listen to B"),
  )
  text(
    "liveDryPlay",
    l.pick("试听处理后", "処理音を試聴", "Listen to filtered"),
  )
  text(
    "liveDrySave",
    l.pick("导出处理音轨", "処理音を保存", "Save filtered WAV"),
  )
  text(
    "liveScan",
    l.pick(
      "扫描尾音与人声", "語尾と声を解析", "Scan releases & vocals",
    ),
  )
  text("liveAll", l.pick("整轨", "全行", "Whole track"))
  text("liveOne", l.pick("当前行", "選択行", "Selected line"))
  title("liveScope", l.pick("对齐范围", "同期範囲", "Alignment range"))
  text(
    "liveRedoLabel",
    l.pick("包含已有打点", "既存時刻も対象", "Include timed lines"),
  )
  text("liveRun", l.pick("双路对齐", "2音源を同期", "Compare & align"))
  text("liveCancel", l.pick("取消", "中止", "Cancel"))
  text(
    "liveFlaggedLabel",
    l.pick("仅看疑点", "要確認のみ", "Flagged only"),
  )
  text(
    "liveThresholdLabel",
    l.pick("差异提示", "ずれの目安", "Flag differences from"),
  )
  text(
    "liveApply",
    l.pick("应用所选", "選択を反映", "Apply selection"),
  )
  text(
    "liveSave",
    l.pick("导出分析报告", "レポート保存", "Save report"),
  )
  text(
    "liveCompareSave",
    l.pick("导出双轨对照", "比較用に保存", "Save A/B project"),
  )
  text("liveStop", l.pick("停止试听", "試聴停止", "Stop preview"))
}

///|
fn Studio::live_controls(self : Studio) -> Unit {
  let d = self.live
  let l = self.locale
  let busy = !d.running.is_empty()
  let none = d.mix is None
  let missing = d.stem is None
  let model = self.ready && self.singing
  let strength = integer("liveStrength")
  let hint = if none {
    l.pick(
      "请先在工作台载入现场音视频和带时间的歌词。", "音源と時刻付き歌詞を開いてください。",
      "Open a live recording and timed lyrics first.",
    )
  } else if missing {
    l.pick(
      "可直接扫描原声。双路对齐请先分离人声，或导入同源、同步的 16 位人声 WAV。",
      "原音だけでも解析できます。2音源同期には分離した歌声または同期済み16 bit WAVが必要です。",
      "Scan the mix directly. For dual alignment, separate vocals or import a synchronized 16-bit vocal WAV.",
    )
  } else if !has_runtime() {
    l.pick(
      "当前为轻量版。双路对齐需要含推理运行时的工作台。",
      "2音源同期には推論ランタイムが必要です。", "Dual alignment requires the full offline editor.",
    )
  } else if !model {
    l.pick(
      "双路对齐需要 nextfire-ja.onnx。锁定行始终跳过。", "nextfire-ja.onnx を選択。固定行は除外します。",
      "Choose nextfire-ja.onnx. Locked rows are always skipped.",
    )
  } else {
    l.pick(
      "锁定行始终跳过。分数仅比较同一句的两种结果，可试听后再应用。",
      "固定行は除外。点数は同じ行内で比較し、試聴してから反映してください。",
      "Locked lines are skipped. Scores compare two readings of the same line. Listen before applying.",
    )
  }
  text(
    "liveHint",
    hint +
    (if strength > 0 {
      if missing {
        l.pick(
          " 处理对象为原声副本。", " 原音コピーに適用。", " Filtering a copy of the mix.",
        )
      } else {
        l.pick(
          " 混响抑制仅作用于 B 路副本。", " 残響抑制は B のコピーのみ。",
          " Filtering only a copy of B.",
        )
      }
    } else {
      ""
    }),
  )
  text(
    "liveMixName",
    if none {
      l.pick("未载入", "未読込", "Not loaded")
    } else {
      d.mix_name
    },
  )
  text(
    "liveVoiceName",
    if missing {
      l.pick("尚未分离", "未分離", "No isolated vocals")
    } else {
      d.stem_name
    },
  )
  text("liveMixPlay", l.pick("试听原声", "原音を試聴", "Listen to A"))
  text(
    "liveModel",
    if self.ready {
      l.pick("释放", "解除", "Unload") +
      " · " +
      (if self.singing { "NextFire" } else { "Kaiwa" })
    } else {
      l.pick("载入歌声模型", "歌唱モデル", "Load singing model")
    },
  )
  text("livePercent", "\{strength}%")
  disable("liveModel", busy || !has_runtime())
  disable("liveMixPlay", none)
  disable("liveSeparate", none || busy || !has_runtime())
  disable("liveLoadVoice", none || busy)
  disable("liveStrength", none || busy)
  disable("liveScan", none || busy)
  disable("editionRun", busy || none || !model)
  disable("editionLocal", busy || none)
  hide("editionReview", d.edition is None)
  disable("editionReview", busy)
  disable("liveRun", busy || missing || !model || none)
  disable("liveSave", busy || (!d.scanned && d.pairs.is_empty()))
  disable(
    "liveApply",
    busy ||
    (!d.accepts.contains(true) && !d.pairs.any(p => p.chosen() is Some(_))),
  )
  hide("liveCompareSave", busy || d.pairs.is_empty())
  hide("liveDrySave", d.dry is None)
  hide("liveDryPlay", d.dry is None)
  hide("liveVoicePlay", missing)
  let changes = d.pairs.count_if(p => p.pick != "none")
  let accepted = d.accepts.count_if(v => v)
  let label = l.pick("应用所选", "選択を反映", "Apply selection")
  text(
    "liveApply",
    if changes + accepted == 0 {
      label
    } else {
      label +
      " · " +
      l.pick(
        "\{changes} 行 / \{accepted} 处尾音",
        "\{changes} 行 / 語尾 \{accepted} 件",
        "\{changes} lines / \{accepted} ends",
      )
    },
  )
  live_inert(busy)
  hide("liveCancel", !busy)
  for id in ["liveScope", "liveRedo", "liveThreshold", "liveFlagged"] {
    disable(id, busy)
  }
  hide("liveFilters", d.tab != "timing" || d.pairs.is_empty())
  for
    (id, tab, label, count) in [
      (
        "liveTimingTab",
        "timing",
        l.pick("逐句对比", "行別比較", "Timing"),
        d.pairs.length(),
      ),
      (
        "liveTailsTab",
        "tails",
        l.pick("尾音", "語尾", "Releases"),
        d.tails.length(),
      ),
      (
        "liveEventsTab",
        "events",
        l.pick("现场人声", "声の変化", "Voice events"),
        d.events.length(),
      ),
    ] {
    text(id, label + " · " + count.to_string())
    attr(id, "aria-pressed", (d.tab == tab).to_string())
    disable(id, busy)
  }
}

///|
fn live_button(
  index : Int32,
  op : String,
  label : String,
  chosen~ : Bool = false,
) -> String {
  "<button type=\"button\" data-action=\"\{op}\" data-index=\"\{index}\" aria-pressed=\"\{chosen}\">\{label}</button>"
}

///|
fn live_threshold() -> Int32 {
  [100, 200, 300, 500][selected_index("liveThreshold").max(0).min(3)]
}

///|
fn Proposal::compare(self : Proposal) -> @moonkara.Decision {
  @moonkara.compare_live(self.a, self.b, threshold_ms=live_threshold())
}

///|
fn live_details(
  p : Proposal,
  choice : @moonkara.Decision,
  l : @ui.Locale,
) -> String {
  guard p.a is Some(a) && p.b is Some(b) && !choice.deltas.is_empty() else {
    return ""
  }
  let body = StringBuilder()
  let limit = live_threshold()
  let caption = l.pick(
    "展开逐字差异", "単位別の差", "Compare each unit",
  )
  body.write_string(
    "<details><summary>\{caption}</summary><table><thead><tr><th>" +
    l.pick("单元", "単位", "Unit") +
    "</th><th>A</th><th>B</th><th>Δ ms</th></tr></thead><tbody>",
  )
  for j, delta in choice.deltas {
    let cls = if delta >= limit { "delta" } else { "" }
    body.write_string(
      "<tr class=\"\{cls}\"><td>\{escape_text(a.cue.marks[j].text)}</td><td>\{clock(a.cue.marks[j].start_ms)}</td><td>\{clock(b.cue.marks[j].start_ms)}</td><td>\{delta}</td></tr>",
    )
  }
  body.write_string(
    "<tr><td>" +
    l.pick("行尾", "語尾", "End") +
    "</td><td>\{clock(a.cue.end_ms)}</td><td>\{clock(b.cue.end_ms)}</td><td>\{choice.tail_ms}</td></tr></tbody></table></details>",
  )
  body.to_string()
}

///|
fn vocal_kind(l : @ui.Locale, kind : String) -> String {
  match kind {
    "cheer" => l.pick("疑似欢呼", "歓声の可能性", "Possible cheering")
    "shout" => l.pick("疑似喊声", "掛け声の可能性", "Possible shout")
    "chorus" =>
      l.pick("疑似合唱", "合唱の可能性", "Possible group vocals")
    "change" =>
      l.pick("疑似主唱切换", "歌い手の変化", "Possible lead change")
    _ => l.pick("歌词外人声", "歌詞外の声", "Voice outside lyrics")
  }
}

///|
fn Studio::live_render(self : Studio, reset : Bool) -> Unit {
  self.live_controls()
  let l = self.locale
  let d = self.live
  let html = StringBuilder()
  let preview = fn(i) {
    if d.stem is Some(_) {
      live_button(i, "listenA", "▶ A") + live_button(i, "listenB", "▶ B")
    } else {
      live_button(i, "play", l.pick("试听", "試聴", "Listen"))
    }
  }
  let keep = l.pick("保留", "元のまま", "Keep")
  let jump = l.pick("定位", "移動", "Locate")
  let mut summary = ""
  match d.tab {
    "timing" => {
      let mut ac = 0
      let mut bc = 0
      let mut recovered = 0
      let mut estimated = 0
      let mut flags = 0
      for i, p in d.pairs {
        let diff = p.compare()
        if p.pick == "mix" {
          ac += 1
        }
        if p.pick == "voice" {
          bc += 1
        }
        if p.pick == "context" {
          recovered += 1
        }
        if p.pick == "estimate" {
          estimated += 1
        }
        if diff.uncertain {
          flags += 1
        } else if checked("liveFlagged") {
          continue
        }
        let cue = self.view.song.cues[p.row]
        let label = match diff.reason {
          "unavailable" if p.recovery_kind == "context" =>
            l.pick(
              "单句未匹配，已结合相邻行补点，请复听", "前後の行を使って再同期しました。要確認",
              "Matched using neighbouring lyrics. Check the timing.",
            )
          "unavailable" if p.recovery_kind == "estimate" =>
            l.pick(
              "未匹配，打点为估算值，请复听", "推定時刻です。要確認",
              "No match. Check the estimated timing.",
            )
          "unavailable" if cue.marks.is_empty() =>
            l.pick(
              "时间不足，保留原行将不会变色", "時間不足。元のままでは色が変わりません",
              "Too little time. This line will stay static.",
            )
          "unavailable" =>
            l.pick(
              "两路均未通过，保留已有打点", "候補なし・既存時刻を維持",
              "Neither matched. Kept existing timing.",
            )
          "mix_only" => l.pick("只有 A 通过", "A のみ", "Only A matched")
          "voice_only" =>
            l.pick("只有 B 通过", "B のみ", "Only B matched")
          "incompatible" =>
            l.pick(
              "分词不同，请试听", "区切りが異なります", "Different segmentation",
            )
          _ => {
            let choice = if diff.choice == "mix" { "A" } else { "B" }
            l.pick(
              "建议 \{choice} · 起点最大差",
              "推奨 \{choice} · 開始の最大差",
              "Suggested \{choice} · max onset Δ",
            ) +
            " \{diff.max_ms} ms · " +
            l.pick("尾差", "語尾", "end Δ") +
            " \{diff.tail_ms} ms"
          }
        }
        let cls = if diff.uncertain { " flag" } else { "" }
        html.write_string(
          "<div class=\"liveProposal\{cls}\"><div class=\"liveText\"><b>\{p.row+1} · \{clock(cue.start_ms)}</b>　\{escape_text(cue.text)}<small>\{label}</small></div><div class=\"inline\">",
        )
        for (op, name, c) in [("mix", "A", p.a), ("voice", "B", p.b)] {
          if c is Some(candidate) {
            html.write_string(
              live_button(
                i,
                op,
                "\{name} · \{candidate.score}",
                chosen=p.pick == op,
              ),
            )
          }
        }
        if p.recovery is Some(_) {
          let name = if p.recovery_kind == "context" {
            l.pick("相邻行补点", "前後行", "Context")
          } else {
            l.pick("估算", "推定", "Estimate")
          }
          html.write_string(
            live_button(
              i,
              p.recovery_kind,
              name,
              chosen=p.pick == p.recovery_kind,
            ),
          )
        }
        let original = if cue.marks.is_empty() {
          l.pick("保留静态", "色変化なし", "Keep static")
        } else {
          keep
        }
        html.write_string(
          live_button(i, "none", original, chosen=p.pick == "none"),
        )
        html.write_string(preview(i))
        html.write_string(live_button(i, "jump", jump))
        html.write_string("</div>" + live_details(p, diff, l) + "</div>")
      }
      if !d.pairs.is_empty() {
        let kept = d.pairs.length() - ac - bc - recovered - estimated
        summary = l.pick(
          "原声 \{ac} 行 · 人声 \{bc} 行 · 保留 \{kept} 行 · 跳过 \{d.skipped} 行 · 疑点 \{flags} 行",
          "原音 \{ac} · 歌声 \{bc} · 維持 \{kept} · 除外 \{d.skipped} · 要確認 \{flags}",
          "Mix \{ac} · Vocals \{bc} · Kept \{kept} · Skipped \{d.skipped} · Flagged \{flags}",
        )
        if recovered + estimated > 0 {
          summary += l.pick(
            " · 相邻行补点 \{recovered} 行 · 估算 \{estimated} 行",
            " · 前後行 \{recovered} · 推定 \{estimated}",
            " · Context \{recovered} · Estimated \{estimated}",
          )
        }
      }
    }
    "tails" => {
      summary = l.pick(
        "逐条试听后勾选。越过截止标签会同步更新该标签。",
        "試聴して選択。終了タグを越える場合はタグも更新します。",
        "Listen before selecting. Extending past a stop updates the marker.",
      )
      for i, t in d.tails {
        let check = if d.accepts[i] { "checked" } else { "" }
        let boundary = if t.crosses_stop {
          l.pick(
            " · 越过截止标签", " · 終了タグを更新", " · Moves stop",
          )
        } else {
          ""
        }
        let strength = t.score
        let lyric = escape_text(self.view.song.cues[t.row].text)
        html.write_string(
          "<div class=\"liveProposal flag\"><label class=\"liveText\"><input type=\"checkbox\" data-tail=\"\{i}\" \{check}><span>\{t.row+1}　\{lyric}<small>\{clock(t.old_ms)} → \{clock(t.end_ms)}　+\{t.end_ms-t.old_ms} ms · \{strength}/100\{boundary}</small></span></label><div class=\"inline\">" +
          preview(i) +
          live_button(i, "jump", jump) +
          "</div></div>",
        )
      }
    }
    _ => {
      summary = l.pick(
        "声学特征推测，乐器和混响也可能触发。点击试听确认，不自动加词。",
        "音響特徴による候補です。楽器や残響でも検出されます。試聴で確認してください。",
        "Acoustic hints only. Instruments or echo can trigger them. No lyrics are inserted.",
      )
      for i, v in d.events {
        let source = if v.row < 0 {
          ""
        } else {
          " · " + (v.row + 1).to_string()
        }
        html.write_string(
          "<div class=\"liveProposal\"><div class=\"liveText\">\{vocal_kind(l,v.kind)}\{source}<small>\{clock(v.start_ms)} – \{clock(v.end_ms)} · \{v.score}/100</small></div><div class=\"inline\">" +
          preview(i) +
          live_button(i, "jump", jump) +
          "</div></div>",
        )
      }
    }
  }
  if html.to_string().is_empty() {
    let help = if d.tab == "timing" && d.pairs.is_empty() {
      l.pick(
        "准备两条音轨和歌声模型后，点击双路对齐。", "音源とモデルを準備し、同期を開始します。",
        "Load both tracks and a singing model to compare.",
      )
    } else if d.tab != "timing" && !d.scanned {
      l.pick(
        "先点击“扫描尾音与人声”。", "「語尾と声を解析」を実行してください。",
        "Run a scan first.",
      )
    } else {
      l.pick("没有匹配的项目", "該当なし", "No matching results")
    }
    html.write_string("<div class=\"liveEmpty\">\{help}</div>")
  }
  text("liveSummary", summary)
  live_list(html.to_string(), reset)
}
