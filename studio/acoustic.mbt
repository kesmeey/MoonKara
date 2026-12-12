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
  #|   const input = document.getElementById("modelFile");
  #|   input.value = "";
  #|   input.onchange = () => {
  #|     const model = input.files[0];
  #|     if (!model || !panel.open) return;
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
  #|         if (panel.engine === worker) done(data.ready ? "" : data.error, !!data.singing);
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
  #|   const worker = panel.engine;
  #|   const audio = Float32Array.from(samples);
  #|   worker.onerror = () => { if (panel.engine === worker) done([]); };
  #|   worker.onmessage = ({data}) => { if (panel.engine === worker) done(data.output ?? []); };
  #|   worker.postMessage({audio}, [audio.buffer]);
  #| }

///|
fn Studio::speech_labels(self : Studio) -> Unit {
  let l = self.locale
  text(
    "acousticText",
    l.pick(
      "日语声学对齐", "日本語の音声アライメント", "Japanese alignment",
    ),
  )
  text(
    "speechTitle",
    l.pick(
      "日语声学对齐 · CTC", "日本語の音声アライメント · CTC",
      "Japanese alignment · CTC",
    ),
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
      "对齐未标注行", "未設定の行を処理", "Align unmarked lines",
    ),
  )
  text(
    "speechGuide",
    l.pick(
      "载入逐行 LRC 和匹配的 WAV，从 models 选择模型。已有逐字时间会保留，缺失的读音可在“样式”里补充。\n歌声用 nextfire-ja.onnx（仅限非商业用途，CC BY-NC-SA 4.0），朗读用 kaiwa-kana-ctc.onnx。",
      "行単位の LRC と WAV を開き、models からモデルを選択します。既存の時刻は維持します。未知語は「書式」で登録できます。\n歌声は nextfire-ja.onnx（非商用のみ、CC BY-NC-SA 4.0）、朗読は kaiwa-kana-ctc.onnx を選択してください。",
      "Open line-timed lyrics and a WAV. Existing word times are preserved. Add missing readings in Style.\nChoose nextfire-ja.onnx for singing (noncommercial only, CC BY-NC-SA 4.0) or kaiwa-kana-ctc.onnx for speech from models.",
    ),
  )
}

///|
fn Studio::speech_controls(self : Studio) -> Unit {
  let l = self.locale
  let blocked = self.busy || !self.ready || self.wav is None
  text(
    "modelName",
    if !self.ready {
      ""
    } else if self.singing {
      "NextFire · CC BY-NC-SA 4.0"
    } else {
      "Kaiwa · kana CTC"
    },
  )
  let song = self.view.song
  disable("model", self.busy || !has_runtime())
  disable("oneLine", blocked || !song.cues[self.view.row].marks.is_empty())
  disable("allLines", blocked || song.timed_count() == song.cues.length())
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
  let msg = if !has_runtime() {
    l.pick(
      "当前是轻量版。运行 setup-acoustic.ps1 后重新构建工作台。",
      "軽量版です。setup-acoustic.ps1 の実行後、再ビルドしてください。",
      "Lite build. Run setup-acoustic.ps1 and rebuild the editor.",
    )
  } else if self.wav is None {
    l.pick(
      "尚未载入 WAV。", "WAV を開いてください。", "No WAV loaded.",
    )
  } else if self.view.song.timed_count() == self.view.song.cues.length() {
    l.pick(
      "所有行都已有逐字时间。请导入逐行 LRC。", "すべての行に時刻があります。行単位の LRC を開いてください。",
      "All lines already have word timing. Import a line-timed LRC.",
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
priv struct Job {
  data : Bytes
  rows : Array[Int32]
  mut song : @moonkara.Project
  mut aligned : Int32
  unknown : Array[String]
}

///|
fn Studio::step(self : Studio, job : Job, index : Int32) -> Unit {
  let l = self.locale
  let n = job.rows.length()
  for i in index..<n {
    let row = job.rows[i]
    let cue = job.song.cues[row]
    let missing = @reading.analyze(cue.text, self.dictionary).filter(s => {
      s.unknown
    })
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
        job.song.align_kana(
          row,
          count,
          logits,
          self.dictionary,
          singing=self.singing,
        ) {
        Ok(song) => {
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
  if a > 0 {
    self.replace({ ..self.view, song: job.song, unit: 0, })
  }
  self.speech_controls()
  text(
    "speechStatus",
    l.pick(
      "完成 \{a} 行，读音缺失 \{u} 行，声音证据不足 \{other} 行。未对齐的行保留原样。",
      "完了 \{a} 行、読み不明 \{u} 行、音声の根拠不足 \{other} 行。未処理の行は維持しました。",
      "Aligned \{a}. Missing readings: \{u}. Insufficient audio: \{other}. Other lines are unchanged.",
    ) +
    missing,
  )
}

///|
fn Studio::start_job(self : Studio, all : Bool) -> Unit {
  guard self.raw_wav is Some(data) && self.ready && !self.busy else { return }
  let rows = []
  for i, cue in self.view.song.cues {
    if cue.marks.is_empty() && (all || i == self.view.row) {
      rows.push(i)
    }
  }
  self.busy = true
  self.speech_controls()
  self.step({ data, rows, song: self.view.song, aligned: 0, unknown: [], }, 0)
}

///|
fn Studio::wire_speech(self : Studio) -> Unit {
  on("acoustic", "click", fn() {
    self.pause()
    self.speech_prompt()
    modal(true)
  })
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
