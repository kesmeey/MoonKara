///|
extern "js" fn reference_media(
  done : (String, FixedArray[Float], FixedArray[Float]) -> Unit,
  failed : () -> Unit,
) -> Unit =
  #| (done,failed) => {
  #|   const panel=document.getElementById("outputPanel");
  #|   const picker=document.getElementById("compareFile");
  #|   picker.value="";
  #|   picker.oncancel=()=>{document.getElementById("compareStatus").textContent=""};
  #|   picker.onchange=async()=>{
  #|     const file=picker.files[0];
  #|     if(!file) return;
  #|     const token=panel.task={};
  #|     const current=()=>panel.open && panel.task===token;
  #|     let ctx;
  #|     try {
  #|       if(file.size>256*1024*1024) throw Error();
  #|       ctx=new OfflineAudioContext(2,1,16000);
  #|       const data=await ctx.decodeAudioData(await file.arrayBuffer());
  #|       if(data.duration>1800 || data.numberOfChannels>2) throw Error();
  #|       if(current()) done(file.name,data.getChannelData(0),data.numberOfChannels===1?new Float32Array(0):data.getChannelData(1));
  #|     } catch { if(current()) failed(); }
  #|   };
  #|   picker.click();
  #| }

///|
extern "js" fn reset_result() -> Unit =
  #| () => {document.getElementById("outputPanel").task=null;}

///|
fn Studio::report_sync(
  self : Studio,
  name : String,
  other : @audio.Envelope,
  bytes : Bytes,
) -> Unit {
  guard self.wav is Some(source) else { return }
  let l = self.locale
  let report = if self.raw_wav is Some(data) {
    @audio.diagnose(source, other, pcm=(data, bytes))
  } else {
    @audio.diagnose(source, other)
  }
  let summary = @ui.sync_summary(report, l)
  text("compareStatus", name + "\n" + summary)
  let details = StringBuilder()
  for item in report.probes {
    let lag = match item.lag_ms {
      None => "—"
      Some(n) => "\{n} ms"
    }
    let origin = if item.source == "waveform" {
      l.pick("波形", "波形", "Waveform")
    } else {
      l.pick("音量", "音量", "Level")
    }
    details.write_string(
      "<div><span>\{clock(item.at_ms)} · \{origin}</span><strong>\{lag}</strong></div>",
    )
  }
  markup("compareBars", details.to_string())
}

///|
/// The browser pass is a quick font and line-width check. libass pixel
/// inspection runs separately in the native app with the output font files.
extern "js" fn text_extent(s : String, font : String, size : Int32) -> Int32 =
  #| (s,font,size) => {
  #|   const ctx=document.createElement("canvas").getContext("2d");
  #|   const width=(text,f)=>{ctx.font='bold '+size+'px "'+font+'",'+f; return ctx.measureText(text).width};
  #|   if(width("W漢i00Ag","monospace")!==width("W漢i00Ag","serif"))return -1;
  #|   return Math.ceil(width(s,"sans-serif"));
  #| }

///|
fn Studio::screen_check(self : Studio) -> Unit {
  reset_result()
  let l = self.locale
  let lines = StringBuilder()
  self.keep_track()
  for i, slot in self.mixer.slots {
    if !slot.track.visible {
      continue
    }
    let s = slot.track.session
    let font = s.settings.font
    if text_extent("W", font, s.settings.size) < 0 {
      let label = l.pick(
        "可能缺少字体", "フォントを確認", "Possible missing font",
      )
      lines.write_string(
        "<div>\{i+1} · \{label} · \{escape_text(font)}</div>",
      )
    }
    let mut count = 0
    let has_timing = s.song.timed_count() > 0
    for j, c in s.song.cues {
      if has_timing && c.marks.is_empty() {
        lines.write_string(
          "<div>\{clock(c.start_ms)} · \{l.static_line(i+1, j+1)}</div>",
        )
      }
      let extent = text_extent(c.text, font, s.settings.size)
      if (if extent < 0 {
          c.text.char_length() * s.settings.size
        } else {
          extent
        }) +
        2 * (s.settings.rim + s.settings.outline) >
        1728 {
        count += 1
        if count <= 8 {
          let msg = l.pick(
            "长句，请检查换行", "折り返しを確認", "Check line wrapping",
          )
          lines.write_string(
            "<div>\{i+1} · \{clock(c.start_ms)} · \{msg} (\{j+1})</div>",
          )
        }
      }
    }
    if count > 8 {
      lines.write_string("<div>+ \{count-8}</div>")
    }
  }
  let result = lines.to_string()
  text(
    "compareStatus",
    l.pick(
      "浏览器估算，最终画面请用 audit 抽检。", "簡易検査。最終確認は audit で。",
      "Browser estimate. Check final pixels with audit.",
    ) +
    (if result.is_empty() { " ✓" } else { "" }),
  )
  markup("compareBars", result)
}

///|
fn Studio::output_labels(self : Studio) -> Unit {
  let l = self.locale
  text("outputTools", l.pick("交付", "出力", "Deliver"))
  text(
    "outputHeading",
    l.pick("导出与质检", "書き出しと検査", "Export and checks"),
  )
  title("outputClose", l.pick("关闭", "閉じる", "Close"))
  text(
    "saveMix",
    l.pick(
      "保存交付项目", "プロジェクト保存", "Save for delivery",
    ),
  )
  text(
    "compareHeading",
    l.pick(
      "音轨同步与字幕预检", "音源と字幕の確認", "Audio sync and subtitle checks",
    ),
  )
  text(
    "compareHint",
    l.pick(
      "载入原唱后选择伴奏。正值表示伴奏偏晚，横线表示无法可靠匹配。只检测，不改变时间。",
      "原曲を開き、伴奏を選択。正の値は遅れ、横線は判定不能です。時刻は変更しません。",
      "Open the original, then compare a backing track. Positive values mean late. A dash means uncertain. No timings change.",
    ),
  )
  text(
    "compareOpen",
    l.pick("选择对比音轨", "比較音源を選択", "Compare audio"),
  )
  text(
    "visualAudit",
    l.pick(
      "检查打点、字体与行宽", "時刻・フォント・行幅を確認",
      "Timing, fonts and width",
    ),
  )
  text(
    "nativeHeading",
    l.pick(
      "本地视频交付", "ローカル動画出力", "Local video delivery",
    ),
  )
  text(
    "nativeHint",
    l.pick(
      "保存项目后打开便携包里的 MoonKara Export，或用下方命令。需安装 FFmpeg。和声版需另选单独的和声录音。",
      "保存後は MoonKara Export または以下のコマンドを使用。FFmpeg が必要です。コーラスは別音源を指定してください。",
      "Save the project, then open MoonKara Export or use the commands below. Requires FFmpeg. Supply an isolated harmony track for the harmony mix.",
    ),
  )
  text(
    "nativeExample", "MoonKara.exe audit MoonKara.moonkara.json\nMoonKara.exe deliver MoonKara.moonkara.json input.mp4 output --backing backing.wav --harmony harmony.wav --alpha --clean",
  )
}

///|
fn Studio::wire_output(self : Studio) -> Unit {
  on("outputTools", "click", fn() {
    self.pause()
    reset_result()
    disable("compareOpen", self.wav is None)
    text("compareStatus", "")
    markup("compareBars", "")
    tool_panel("outputPanel", true)
  })
  on("outputClose", "click", fn() { tool_panel("outputPanel", false) })
  on("saveSrt", "click", fn() {
    save("MoonKara.srt", self.export_tracks(format="srt"))
  })
  on("saveVtt", "click", fn() {
    save("MoonKara.vtt", self.export_tracks(format="vtt"))
  })
  on("saveMix", "click", fn() { save("MoonKara.moonkara.json", self.capture()) })
  on("visualAudit", "click", fn() { self.screen_check() })
  on("compareOpen", "click", fn() {
    let fail_read = fn() {
      text(
        "compareStatus",
        self.locale.pick(
          "无法读取，请使用半小时以内的单声道或立体声音频。",
          "30分以内のモノラルかステレオ音源を指定してください。",
          "Choose a readable mono/stereo track up to 30 minutes.",
        ),
      )
    }
    reset_result()
    markup("compareBars", "")
    text("compareStatus", "…")
    reference_media(
      fn(name, left, right) {
        let wav = if right.is_empty() {
          @audio.encode_wav(left, 16000)
        } else {
          @audio.encode_wav(left, 16000, right~)
        }
        if wav is Ok(bytes) && @audio.decode_wav(bytes) is Ok(levels) {
          self.report_sync(name, levels, bytes)
        } else {
          fail_read()
        }
      },
      fail_read,
    )
  })
}
