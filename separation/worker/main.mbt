///|
/// Only the browser runtime and tensor calls cross this boundary.
extern "js" fn listen(handler : (Bytes) -> Unit) -> Unit =
  #| handler => {
  #|   self.onmessage = async ({data}) => {
  #|     const inputs = new Map();
  #|     try {
  #|       for (const file of data.files) {
  #|         const bytes = new Uint8Array(await file.arrayBuffer());
  #|         const digest = await crypto.subtle.digest("SHA-256", bytes);
  #|         inputs.set(Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, "0")).join(""), bytes);
  #|       }
  #|       const voice = inputs.get("bdc16ab6bf6117ddd4842c19e80e40e2be188fc555295064d424616b0224ac97");
  #|       const backing = inputs.get("671ace17acd3720674a2bc14de32ac6292453dec20d9eb0ba4255d4ad8e3d8c0");
  #|       if (!voice || !backing) { self.postMessage({error:"hash"}); return; }
  #|       const url = (content, type) => URL.createObjectURL(new Blob([content], {type}));
  #|       const module = url(data.runtime,"text/javascript");
  #|       const mjs = url(data.loader,"text/javascript");
  #|       const wasm = url(data.wasm,"application/wasm");
  #|       try {
  #|         const ort = await import(module);
  #|         ort.env.wasm.numThreads = 1;
  #|         ort.env.wasm.wasmPaths = {mjs,wasm};
  #|         const opts = {executionProviders:["wasm"]};
  #|         const vocals = await ort.InferenceSession.create(voice,opts);
  #|         const music = await ort.InferenceSession.create(backing,opts);
  #|         self.evaluate = async values => {
  #|           const x = new ort.Tensor("float32",Float32Array.from(values),[2,1,512,1024]);
  #|           const infer = async net => {
  #|             const {y} = await net.run({x});
  #|             if (y.dims.join() !== "2,1,512,1024") throw Error("Unexpected Spleeter shape");
  #|             return y.data;
  #|           };
  #|           return [await infer(vocals),await infer(music)];
  #|         };
  #|       } finally { for (const path of [module,mjs,wasm]) URL.revokeObjectURL(path); }
  #|       handler(data.wav);
  #|     } catch (e) { console.error(e); self.postMessage({error:"inference"}); }
  #|   };
  #| }

///|
extern "js" fn infer(
  values : FixedArray[Float],
  done : (FixedArray[Float], FixedArray[Float]) -> Unit,
) -> Unit =
  #| (values,done) => {
  #|   self.evaluate(values).then(([v,b]) => done(v,b)).catch(error => {
  #|     console.error(error);
  #|     self.postMessage({error:"inference"});
  #|   });
  #| }

///|
extern "js" fn failure(code : String) -> Unit =
  #| error => { self.postMessage({error}); }

///|
extern "js" fn progress(index : Int32, total : Int32) -> Unit =
  #| (index,total) => { self.postMessage({index,total}); }

///|
extern "js" fn publish(voice : Bytes, music : Bytes) -> Unit =
  #| (voice,music) => { self.postMessage({voice,music},[voice.buffer,music.buffer]); }

///|
fn advance(track : @separation.Track) -> Unit {
  let (block, total) = track.progress()
  if block == total {
    guard track.finish() is Some((voice, music)) else {
      failure("inference")
      return
    }
    publish(voice, music)
    return
  }
  progress(block + 1, total)
  guard track.features() is Some(values) else {
    failure("inference")
    return
  }
  infer(values, fn(v, b) {
    if track.accept(v, b) {
      advance(track)
    } else {
      failure("inference")
    }
  })
}

///|
fn main {
  listen(fn(wav) {
    match @separation.prepare(wav) {
      Ok(t) => advance(t)
      Err(err) => failure(err)
    }
  })
}
