///|
extern "js" fn stems_modal(open : Bool) -> Unit =
  #| open => { const d = document.getElementById("splitDialog"); open ? d.showModal() : d.close(); }

///|
extern "js" fn terminate_split() -> Unit =
  #| () => {
  #|   const d = document.getElementById("splitDialog");
  #|   d.worker?.terminate();
  #|   if (d.workerUrl) URL.revokeObjectURL(d.workerUrl);
  #|   d.workerUrl = null;
  #|   d.worker = null;
  #|   document.getElementById("stemFiles").onchange = null;
  #|   document.getElementById("stemFiles").value = "";
  #| }

///|
extern "js" fn choose_stems(
  wav : Bytes,
  progress : (Int32, Int32) -> Unit,
  fail : (String) -> Unit,
  done : (Bytes, Bytes) -> Unit,
) -> Unit =
  #| (wav, progress, fail, done) => {
  #|   const d = document.getElementById("splitDialog");
  #|   const input = document.getElementById("stemFiles");
  #|   input.value = "";
  #|   input.onchange = () => {
  #|     const files = Array.from(input.files);
  #|     if (!d.open || !files.length || d.worker) return;
  #|     if (files.map(f => f.size).sort().join() !== "39318336,39318343") { fail("hash"); return; }
  #|     progress(0,0);
  #|     try {
  #|       const payload = id => document.getElementById(id).textContent;
  #|       d.workerUrl = URL.createObjectURL(new Blob([payload("stems-worker")], {type:"text/javascript"}));
  #|       const worker = new Worker(d.workerUrl);
  #|       d.worker = worker;
  #|       worker.onerror = () => { if (d.worker === worker) fail("inference"); };
  #|       worker.onmessage = ({data}) => {
  #|         if (d.worker !== worker || !d.open) return;
  #|         if (data.error) fail(data.error);
  #|         else if (data.voice && data.music) done(data.voice,data.music);
  #|         else progress(data.index,data.total);
  #|       };
  #|       const runtime = atob(payload("ort-runtime")), loader = atob(payload("ort-loader"));
  #|       const raw = atob(payload("ort-wasm")), wasm = new Uint8Array(raw.length);
  #|       for (let i = 0; i < raw.length; i++) wasm[i] = raw.charCodeAt(i);
  #|       worker.postMessage({wav, files, runtime, loader, wasm}, [wasm.buffer]);
  #|     } catch { fail("inference"); }
  #|   };
  #|   input.click();
  #| }

///|
extern "js" fn download_stem(name : String, pcm : Bytes) -> Unit =
  #| (name,pcm) => {
  #|   const a = document.createElement("a");
  #|   a.download = name;
  #|   a.href = URL.createObjectURL(new Blob([pcm], {type:"audio/wav"}));
  #|   a.click();
  #|   setTimeout(() => URL.revokeObjectURL(a.href),3000);
  #| }

///|
extern "js" fn same_recording(a : Bytes, b : Bytes) -> Bool =
  #| (a,b) => a === b

///|
priv struct Stems {
  source : Bytes
  name : String
  voice : Bytes
  backing : Bytes
}

///|
fn Studio::stems_labels(self : Studio) -> Unit {
  let l = self.locale
  text(
    "stemsText",
    l.pick("人声分离", "ボーカル分離", "Separate vocals"),
  )
  text(
    "splitTitle",
    l.pick(
      "人声分离 · Spleeter", "ボーカル分離 · Spleeter", "Vocal separation · Spleeter",
    ),
  )
  title(
    "splitClose",
    l.pick(
      "关闭并取消进行中的分离", "閉じて処理を中止", "Close and cancel active separation",
    ),
  )
  text(
    "splitGuide",
    l.pick(
      "载入音频后，在 models/spleeter 文件夹中同时选中 vocals.onnx 和 accompaniment.onnx。处理在本机完成。关闭此窗口可取消正在执行的任务。",
      "音源を開き、models/spleeter の vocals.onnx と accompaniment.onnx を同時に選択してください。ローカルで処理します。この画面を閉じると中止します。",
      "Open audio and select both vocals.onnx and accompaniment.onnx from models/spleeter. Processing stays on your device. Close this dialog to cancel a running job.",
    ),
  )
  text(
    "splitChoose",
    l.pick(
      "选择两个模型", "2 ファイルを選択", "Choose both models",
    ),
  )
  text(
    "stemVoice",
    l.pick("使用人声校准", "ボーカルで調整", "Use vocals"),
  )
  text(
    "stemBacking",
    l.pick("使用伴奏试听", "伴奏を試聴", "Use backing"),
  )
  text(
    "saveVoice",
    l.pick("导出人声 WAV", "ボーカルを保存", "Save vocals WAV"),
  )
  text(
    "saveBacking",
    l.pick("导出伴奏 WAV", "伴奏を保存", "Save backing WAV"),
  )
  text(
    "stemOriginal",
    l.pick("切回原声", "原音に戻す", "Use original"),
  )
  text("stemClear", l.pick("清除缓存", "結果を破棄", "Discard stems"))
}

///|
fn Studio::split_ready(self : Studio, cached : Bool) -> Unit {
  let l = self.locale
  hide("splitResults", !cached)
  hide("splitChoose", cached)
  let long = self.raw_wav is Some(bytes) && bytes.length() > 134217728
  disable("splitChoose", self.wav is None || !has_runtime() || long)
  text("splitSource", self.wav_name)
  text(
    "splitStatus",
    if cached {
      l.pick(
        "分离完成。选用人声后可继续日语声学对齐。更换音频前，请先保存需要的音轨。",
        "分離完了。ボーカルを選ぶと音声アライメントに使えます。音源の変更前に保存してください。",
        "Ready. Use vocals for speech alignment. Save your stems before opening another recording.",
      )
    } else if !has_runtime() {
      l.pick(
        "请运行 setup-separation.ps1 后重新构建工作台。", "setup-separation.ps1 を実行し、再ビルドしてください。",
        "Run setup-separation.ps1 and rebuild the editor.",
      )
    } else if self.wav is None {
      l.pick(
        "请先载入音频。", "先に音源を開いてください。", "Load audio first.",
      )
    } else if long {
      l.pick(
        "请使用不超过 128 MiB 的 WAV。", "128 MiB 以下の WAV を指定してください。",
        "Choose a WAV of at most 128 MiB.",
      )
    } else {
      l.pick(
        "模型文件会在本机校验。分离结果可能保留部分乐器或人声。",
        "モデルを検証します。楽器や声の一部が残ることがあります。",
        "Model files will be verified. Some instruments or vocals may bleed through.",
      )
    },
  )
}

///|
fn Studio::wire_stems(self : Studio) -> Unit {
  let mut cache : Stems? = None
  on("stems", "click", fn() {
    self.pause()
    match (self.raw_wav, cache) {
      (Some(x), Some(c)) if same_recording(x, c.source) ||
        same_recording(x, c.voice) ||
        same_recording(x, c.backing) => ()
      _ => cache = None
    }
    self.split_ready(cache is Some(_))
    stems_modal(true)
  })
  on("splitClose", "click", fn() { stems_modal(false) })
  on("splitDialog", "close", terminate_split)
  on("detach", "click", fn() { cache = None })
  on("wav", "media-ready", fn() { cache = None })
  on("splitChoose", "click", fn() {
    guard self.raw_wav is Some(source) else { return }
    let name = self.wav_name
    let l = self.locale
    choose_stems(
      source,
      fn(i, n) {
        disable("splitChoose", true)
        text(
          "splitStatus",
          if n == 0 {
            l.pick(
              "正在校验并加载模型…", "モデルを検証中…", "Validating and loading models…",
            )
          } else {
            l.pick("正在分离", "分離中", "Separating") +
            " · \{i} / \{n}"
          },
        )
      },
      fn(code) {
        terminate_split()
        disable("splitChoose", false)
        text(
          "splitStatus",
          match code {
            "hash" =>
              l.pick(
                "请同时选择两个正确的 Spleeter 模型。", "指定の Spleeter モデルを両方選択してください。",
                "Select the two matching Spleeter models together.",
              )
            "unsupported_wav" =>
              l.pick(
                "支持 8–96 kHz 的 16 位 PCM WAV。", "8–96 kHz の 16 ビット PCM WAV が必要です。",
                "Use a 16-bit PCM WAV at 8–96 kHz.",
              )
            _ =>
              l.pick(
                "分离未完成，原音频保持不变。请检查模型和可用内存。",
                "分離できませんでした。モデルとメモリを確認してください。",
                "Separation failed. Check the files and available memory.",
              )
          },
        )
      },
      fn(voice, backing) {
        terminate_split()
        cache = Some({ source, name, voice, backing, })
        self.live.set_sources(source, name, Some(voice), "vocals.wav")
        self.split_ready(true)
      },
    )
  })
  on("saveVoice", "click", fn() {
    if cache is Some(c) {
      download_stem("vocals.wav", c.voice)
    }
  })
  on("saveBacking", "click", fn() {
    if cache is Some(c) {
      download_stem("accompaniment.wav", c.backing)
    }
  })
  on("stemVoice", "click", fn() {
    if cache is Some(c) {
      self.load_wave("vocals.wav", c.voice)
      stems_modal(false)
    }
  })
  on("stemBacking", "click", fn() {
    if cache is Some(c) {
      self.load_wave("accompaniment.wav", c.backing)
      stems_modal(false)
    }
  })
  on("stemOriginal", "click", fn() {
    if cache is Some(c) {
      self.load_wave(c.name, c.source)
      stems_modal(false)
    }
  })
  on("stemClear", "click", fn() {
    if cache is Some(c) {
      self.load_wave(c.name, c.source)
    }
    cache = None
    self.live.clear_live()
    self.split_ready(false)
  })
}
