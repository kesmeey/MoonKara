///|
/// A single local worker holds the model. Terminating it cancels pending
/// requests without applying partial edits and releases the WASM heap.
extern "js" fn has_runtime() -> Bool =
  #| () => !!document.getElementById("ort-runtime").textContent

///|
extern "js" fn modal(open : Bool) -> Unit =
  #| open => { const d=document.getElementById("speech"); open ? d.showModal() : d.close(); }

///|
extern "js" fn close_engine() -> Unit =
  #| () => {
  #|   const panel = document.getElementById("speech");
  #|   panel.engine?.terminate();
  #|   if (panel.engineURL) URL.revokeObjectURL(panel.engineURL);
  #|   panel.engineURL = null;
  #|   panel.engine = null;
  #| }

///|
extern "js" fn launch(
  loading : () -> Unit,
  done : (String, Bool) -> Unit,
) -> Unit =
  #| (loading, done) => {
  #|   const panel = document.getElementById("speech");
  #|   const live = document.getElementById("liveDialog");
  #|   const owner = live.open ? live : panel;
  #|   const input = document.getElementById(live.open ? "liveModelFile" : "modelFile");
  #|   input.value = "";
  #|   input.onchange = () => {
  #|     const model = input.files[0];
  #|     if (!model || !owner.open) return;
  #|     if (![356148324,355292182].includes(model.size)) { done("model_hash",false); return; }
  #|     loading();
  #|     try {
  #|       const payload = id => document.getElementById(id).textContent;
  #|       const url = URL.createObjectURL(new Blob([payload("ort-worker")], {type:"text/javascript"}));
  #|       panel.engineURL = url;
  #|       const worker = new Worker(url);
  #|       panel.engine = worker;
  #|       worker.onerror = () => { if (panel.engine === worker) done("model_load",false); };
  #|       worker.onmessage = ({data}) => {
  #|         URL.revokeObjectURL(url);
  #|         if (owner.open && panel.engine === worker) done(data.ready ? "" : data.error, !!data.singing);
  #|       };
  #|       const runtime = atob(payload("ort-runtime"));
  #|       const raw = atob(payload("ort-wasm"));
  #|       const wasm = new Uint8Array(raw.length);
  #|       for (let i = 0; i < raw.length; i++) wasm[i] = raw.charCodeAt(i);
  #|       const loader = atob(payload("ort-loader"));
  #|       worker.postMessage({model, runtime, wasm, loader}, [wasm.buffer]);
  #|     } catch (e) { console.error("Launch:",e); done("model_load",false); }
  #|   };
  #|   input.click();
  #| }

///|
extern "js" fn infer(
  samples : FixedArray[Float],
  done : (FixedArray[Float]) -> Unit,
) -> Unit =
  #| (samples, done) => {
  #|   const panel = document.getElementById("speech");
  #|   const live = document.getElementById("liveDialog");
  #|   const owner = live.open ? live : panel;
  #|   const worker = panel.engine;
  #|   const audio = Float32Array.from(samples);
  #|   worker.onerror = () => { if (panel.engine === worker) done([]); };
  #|   worker.onmessage = ({data}) => { if (owner.open && panel.engine === worker) done(data.output ?? []); };
  #|   worker.postMessage({audio}, [audio.buffer]);
  #| }

///|
fn Studio::speech_labels(self : Studio) -> Unit {
  let l = self.locale
  self.plain_labels()
  self.range_labels()
  text(
    "acousticText",
    l.pick(
      "日语声学对齐", "日本語の音声同期", "Japanese alignment",
    ),
  )
  text(
    "speechTitle",
    l.pick("歌词自动对齐", "歌詞の自動同期", "Align lyrics"),
  )
  title(
    "speechClose",
    l.pick(
      "关闭并取消当前任务", "処理を中止して閉じる", "Cancel and close",
    ),
  )
  text(
    "oneLine",
    l.pick("对齐选中行", "選択した行を処理", "Align selected line"),
  )
  text(
    "allLines",
    l.pick(
      "对齐待打点和估算行", "未設定・推定の行を処理", "Align untimed and estimated lines",
    ),
  )
  text(
    "speechGuide",
    l.pick(
      "从 models 选择日语模型。歌声用 nextfire-ja.onnx（仅限非商业用途，CC BY-NC-SA 4.0），朗读用 kaiwa-kana-ctc.onnx。生僻词可在“样式”中补充读音。",
      "models から日本語モデルを選択します。歌声は nextfire-ja.onnx（非商用のみ、CC BY-NC-SA 4.0）、朗読は kaiwa-kana-ctc.onnx。未知語は「書式」で登録できます。",
      "Choose a Japanese model from models. Use nextfire-ja.onnx for singing (noncommercial only, CC BY-NC-SA 4.0) or kaiwa-kana-ctc.onnx for speech. Add readings in Style.",
    ),
  )
}

///|
fn Studio::speech_controls(self : Studio) -> Unit {
  let l = self.locale
  let blocked = self.busy || !self.ready || self.part_levels() is None
  let empty = self.plain.trim().is_empty()
  disable("timedTab", self.busy)
  disable("plainTab", self.busy)
  disable("rangeTab", self.busy)
  self.range_controls()
  disable("plainInput", self.busy)
  disable("plainDraft", self.busy || self.part_levels() is None || empty)
  disable("runPlain", blocked || empty)
  text(
    "modelName",
    (if !self.ready {
      ""
    } else if self.singing {
      "NextFire · CC BY-NC-SA 4.0"
    } else {
      "Kaiwa · kana CTC"
    }) +
    (if self.mixer.current().part_audio is Some(stem) {
      (if self.ready { " · " } else { "" }) + stem.name
    } else {
      ""
    }),
  )
  let song = self.view.song
  disable("model", self.busy || !has_runtime())
  disable("oneLine", blocked || !self.can_retry(self.view.row))
  disable(
    "allLines",
    blocked ||
    (
      song.timed_count() == song.cues.length() &&
      !self.review.estimated.any(i => self.can_retry(i))
    ),
  )
  text(
    "model",
    if self.ready {
      l.pick("释放模型", "モデルを解放", "Unload model")
    } else {
      l.pick("选择模型", "モデルを開く", "Open model")
    },
  )
}

///|
fn Studio::speech_prompt(self : Studio) -> Unit {
  let l = self.locale
  let msg = if self.alignment is WholeSong && self.part_levels() is None {
    l.pick(
      "请先关闭此窗口并载入音频。重新打开“纯文本”可继续编辑。",
      "この画面を閉じて音源を開き、「テキスト」に戻ってください。",
      "Close this dialog, load audio, then reopen Plain text to continue.",
    )
  } else if self.alignment is WholeSong && self.plain.trim().is_empty() {
    l.pick(
      "粘贴与音频顺序一致的歌词，每行一句。", "音源と同じ順序で歌詞を一行ずつ貼り付けてください。",
      "Paste lyrics in the order sung, one line per phrase.",
    )
  } else if self.alignment is WholeSong && !self.ready {
    l.pick(
      "可先按音量估算草稿。日语声学对齐需加载本机模型。",
      "音量から下書きを作れます。日本語の音声同期にはモデルが必要です。",
      "Draft from audio levels, or load a Japanese model for acoustic alignment.",
    )
  } else if !has_runtime() {
    l.pick(
      "当前是轻量版。运行 setup-acoustic.ps1 后重新构建工作台。",
      "軽量版です。setup-acoustic.ps1 の実行後、再ビルドしてください。",
      "Lite build. Run setup-acoustic.ps1 and rebuild the editor.",
    )
  } else if self.part_levels() is None {
    l.pick(
      "尚未载入音频。", "音源を開いてください。", "No audio loaded.",
    )
  } else if self.alignment is TimedLines &&
    self.view.song.timed_count() == self.view.song.cues.length() &&
    !self.review.estimated.any(i => self.can_retry(i)) {
    l.pick(
      "所有行都已有逐字时间。可切换到“局部”重做选定行。",
      "すべての行に時刻があります。「範囲」で選んだ行を再同期できます。",
      "All lines have timing. Use Selection to realign specific lines.",
    )
  } else if !self.ready {
    l.pick(
      "请选择本机的模型文件。", "ローカルのモデルを選択してください。",
      "Choose the local model file.",
    )
  } else {
    l.pick(
      "模型就绪。关闭弹窗可取消正在执行的任务。", "準備完了。閉じると処理を中止します。",
      "Ready. Close this dialog to cancel a running job.",
    )
  }
  text("speechStatus", msg)
  self.speech_controls()
}

///|
fn Studio::cancel_speech(self : Studio) -> Unit {
  close_engine()
  self.busy = false
  self.ready = false
  self.speech_controls()
}

///|
fn Studio::speech_error(self : Studio, code : String) -> Unit {
  self.cancel_speech()
  let l = self.locale
  text(
    "speechStatus",
    if code == "model_hash" {
      l.pick(
        "文件与指定模型的校验值不符。", "ファイルが指定モデルと一致しません。",
        "The file does not match the pinned model.",
      )
    } else {
      l.pick(
        "模型加载或推理失败，歌词未更改。请检查文件和浏览器内存。",
        "モデルの読込または推論に失敗しました。歌詞は変更していません。",
        "Model error. Lyrics unchanged. Check the file and browser memory.",
      )
    },
  )
}

///|
fn Studio::can_retry(self : Studio, i : Int32) -> Bool {
  !self.view.notes.locked.contains(i) &&
  (self.view.song.cues[i].marks.is_empty() || self.review.estimated.contains(i))
}

///|
priv struct Job {
  replaced : Array[Int32]
  data : Bytes
  rows : Array[Int32]
  mut song : @moonkara.Project
  mut aligned : Int32
  unknown : Array[String]
  weak : Array[(Int32, Int32)]
}

///|
fn Studio::step(self : Studio, job : Job, index : Int32) -> Unit {
  let l = self.locale
  let n = job.rows.length()
  for i in index..<n {
    let row = job.rows[i]
    let cue = job.song.cues[row]
    let missing = @reading.analyze(
      cue.text,
      self.dictionary,
      pins=self.view.notes.on_line(row),
    ).filter(s => s.unknown)
    if !missing.is_empty() {
      job.unknown.push("\{row+1} · " + missing.map(s => s.text).join("、"))
      continue
    }
    guard job.song.window_end(row) is Some(end) &&
      @audio.samples16k(job.data, cue.start_ms, end) is Some(samples) else {
      continue
    }
    text(
      "speechStatus",
      l.pick("对齐中", "処理中", "Aligning") +
      " · \{i+1} / \{n} · \{cue.text}",
    )
    let count = samples.length()
    infer(samples, fn(logits) {
      if logits.is_empty() {
        self.speech_error("inference")
        return
      }
      match
        job.song.align_kana_report(
          row,
          count,
          logits,
          self.dictionary,
          pins=self.view.notes.on_line(row),
          retry_estimate=self.review.estimated.contains(row),
          singing=self.singing,
        ) {
        Ok((song, weak)) => {
          for unit in weak {
            job.weak.push((row, unit))
          }
          job.replaced.push(row)
          job.song = song
          job.aligned += 1
        }
        Err("unknown_word") => job.unknown.push("\{row+1} · \{cue.text}")
        Err("invalid_scores") => {
          self.speech_error("inference")
          return
        }
        Err(_) => ()
      }
      self.step(job, i + 1)
    })
    return
  }
  self.busy = false
  let a = job.aligned
  let u = job.unknown.length()
  let missing = if u == 0 { "" } else { "\n" + job.unknown.join("\n") }
  let other = n - a - u
  // After a failed mixed-language window, estimate only the attempted
  // untimed rows. Mark every such result explicitly in the review queue.
  let estimated = self.review.estimated.filter(i => !job.replaced.contains(i))
  let old_count = estimated.length()
  if self.part_levels() is Some(wav) && a < n {
    let rows = job.rows.filter(i => {
      job.song.cues[i].marks.is_empty() &&
      job.song.cues[i].text
      .iter()
      .any(c => {
        c.is_ascii_alphabetic() || c is ('Ａ'..<='Ｚ' | 'ａ'..<='ｚ')
      })
    })
    if !rows.is_empty() {
      let fallback = job.song.draft(wav, rows~)
      for i in rows {
        if !fallback.project.cues[i].marks.is_empty() {
          estimated.push(i)
        }
      }
      job.song = fallback.project
    }
  }
  let f = estimated.count_if(i => job.rows.contains(i))
  if a > 0 || estimated.length() > old_count {
    let repairs = job.weak.filter(p => job.replaced.contains(p.0))
    let (song, _) = job.song.repair_phrases(
      repairs,
      self.view.notes,
      self.part_levels(),
    )
    self.replace({ ..self.view, song, unit: 0, }, evidence=job.weak, estimated~)
  }
  self.speech_controls()
  text(
    "speechStatus",
    l.pick(
      "完成 \{a} 行声学对齐。读音缺失 \{u} 行，证据不足 \{other} 行。其中按音量估算 \{f} 行，待打点 \{n-a-f} 行。",
      "同期 \{a} 行。読み不明 \{u} 行、根拠不足 \{other} 行。うち音量推定 \{f} 行、未設定 \{n-a-f} 行。",
      "Aligned \{a}. Missing readings: \{u}. Weak evidence: \{other}. Level estimates: \{f}. Untimed: \{n-a-f}.",
    ) +
    missing,
  )
}

///|
fn Studio::start_job(self : Studio, all : Bool) -> Unit {
  guard self.part_wav() is Some(data) && self.ready && !self.busy else {
    return
  }
  let rows = []
  for i in 0..<self.view.song.cues.length() {
    if (all || i == self.view.row) && self.can_retry(i) {
      rows.push(i)
    }
  }
  self.busy = true
  self.speech_controls()
  self.step(
    {
      data,
      rows,
      song: self.view.song,
      aligned: 0,
      replaced: [],
      unknown: [],
      weak: self.review.weak.copy(),
    },
    0,
  )
}

///|
fn Studio::wire_speech(self : Studio) -> Unit {
  self.wire_plain()
  self.wire_range()
  on("acoustic", "click", fn() { self.open_alignment(TimedLines) })
  on("speechClose", "click", fn() { modal(false) })
  on("speech", "close", fn() { if self.busy { self.cancel_speech() } })
  on("model", "click", fn() {
    if self.ready {
      self.cancel_speech()
      self.speech_prompt()
      return
    }
    launch(
      fn() {
        self.busy = true
        self.speech_controls()
        text(
          "speechStatus",
          self.locale.pick(
            "正在校验并加载模型…", "モデルを検証中…", "Validating and loading model…",
          ),
        )
      },
      fn(err, singing) {
        if !err.is_empty() {
          self.speech_error(err)
          return
        }
        self.busy = false
        self.ready = true
        self.singing = singing
        self.speech_prompt()
      },
    )
  })
  on("oneLine", "click", fn() { self.start_job(false) })
  on("allLines", "click", fn() { self.start_job(true) })
}
