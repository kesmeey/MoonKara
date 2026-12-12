// Isolated runtime adapter. PCM preparation, label mapping, CTC and edits are MoonBit.
let session, ort, singing;
self.onmessage = async ({ data }) => {
  try {
    if (data.model) {
      const model = new Uint8Array(await data.model.arrayBuffer());
      const digest = await crypto.subtle.digest("SHA-256", model);
      const hash = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2,"0")).join("");
      singing = hash === "1bc01b3c557af45da902b2e064370aa1d668f1909c3cb35b12fa13bbe49fd32a";
      if (!singing && hash !== "a1f2bab0730eb63eaedcc24f79d23d976a64fdecf86b8cf0ccc5b10bf14126ee") {
        self.postMessage({ error: "model_hash" });
        return;
      }
      const moduleUrl = URL.createObjectURL(new Blob([data.runtime], {type:"text/javascript"}));
      try { ort = await import(moduleUrl); } finally { URL.revokeObjectURL(moduleUrl); }
      ort.env.wasm.numThreads = 1;
      const wasm = URL.createObjectURL(new Blob([data.wasm], {type:"application/wasm"}));
      const loader = URL.createObjectURL(new Blob([data.loader], {type:"text/javascript"}));
      ort.env.wasm.wasmPaths = {mjs: loader, wasm};
      try {
        session = await ort.InferenceSession.create(model, {
          executionProviders: ["wasm"], graphOptimizationLevel: "all",
        });
      } finally { URL.revokeObjectURL(loader); URL.revokeObjectURL(wasm); }
      self.postMessage({ ready: true, singing });
      return;
    }
    const samples = new ort.Tensor("float32", data.audio, [1, data.audio.length]);
    const { logits } = await session.run({ samples });
    if (logits.dims.length !== 3 || logits.dims[0] !== 1 || logits.dims[2] !== (singing ? 32 : 85)) {
      throw Error("Unexpected logits shape");
    }
    const output = logits.data.slice();
    self.postMessage({ output }, [output.buffer]);
  } catch (error) {
    console.error(error);
    self.postMessage({ error: data.model ? "model_load" : "inference" });
  }
};
