// Package the compiled MoonBit entry point, styles and Japanese fixture for file://.
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

process.chdir(fileURLToPath(new URL("../", import.meta.url)));
execFileSync("moon", ["build", "studio", "separation/worker", "studio/analysis", "--target", "js", "--release", "--deny-warn"], { stdio: "inherit" });
const read = path => readFileSync(path, "utf8");
const dir = ".tools/acoustic/package/dist/";
function verified(filename, expected) {
  const data = readFileSync(filename);
  if (createHash("sha256").update(data).digest("hex") !== expected) throw Error("Invalid asset: " + filename);
  return data;
}
const full = !process.argv.includes("--lite");
const bundled = full && existsSync(dir + "ort.wasm.bundle.min.mjs");
const dictionary = full && existsSync(".tools/dictionary/reading.lex");
const asset = (filename, hash) => verified(dir + filename, hash).toString("base64");
const lex = (filename, hash) => dictionary ? verified(".tools/dictionary/" + filename, hash).toString("utf8") : "";
const lexicon = lex("reading.lex", "901717e2c5b5e88d08040074b598e518a399444ecf655804700d34a453c526e4");
const license = lex("COPYING", "0cc49a2743d845a9f3ea44ec3d7a6acc0aa8f0380772020310f3389713c45cbc");
const loader = bundled ? asset("ort-wasm-simd-threaded.mjs", "30dd851d9c00622940500f71ddd2ff8820c5cb65270816080175b958705385a8") : "";
const runtime = bundled ? asset("ort.wasm.bundle.min.mjs", "e53392ea5f0e654acf1866c16564b340661ed5d238f692c3c2bd40b940f924a2") : "";
const wasm = bundled ? asset("ort-wasm-simd-threaded.wasm", "71aef04959c5c1b6de461b6538e2058e306610034a85aad2742d0c7fd4533fe4") : "";
const output = read("studio/index.html")
  .replace("<!--TIMELINE-->", () => read("studio/timeline.html"))
  .replace("<!--LIVE-->", () => read("studio/live.html"))
  .replace("<!--STEMS-->", () => read("studio/stems.html"))
  .replace("<!--SESSION-->", () => read("studio/session.html"))
  .replace("<!--TOOLS-->", () => read("studio/tools.html"))
  .replace("<!--TRACKS-->", () => read("studio/tracks.html"))
  .replace("/*LEXICON*/", () => lexicon)
  .replace("/*LEX_LICENSE*/", () => license)
  .replace("/*LIVE_WORKER*/", () => read("_build/js/release/build/studio/analysis/analysis.js").replace(/<\/script/gi, "<\\/script"))
  .replace("/*STEMS_WORKER*/", () => bundled ? read("_build/js/release/build/separation/worker/worker.js").replace(/<\/script/gi, "<\\/script") : "")
  .replace("<!--PROJECT_LICENSES-->", () =>
    "<!-- MoonKara\n" + read("LICENSE") + "\n\nMiliKara\n" + read("tools/windows/MiliKara.LICENSE.txt") + "\n-->")
  .replace("<!--ORT_LICENSE-->", () => bundled ? "<!-- ONNX Runtime Web 1.22.0\n" + read("studio/onnxruntime.LICENSE.txt") + "-->" : "")
  .replace("/*WORKER*/", () => read("studio/inference.mjs"))
  .replace("/*RUNTIME*/", () => runtime)
  .replace("/*LOADER*/", () => loader)
  .replace("/*WASM*/", () => wasm)
  .replace("/*STYLES*/", () => ["style", "preferences", "timeline", "stems", "session", "review", "preview", "tracks","tools","live"].map(name => read("studio/" + name + ".css")).join("\n"))
  .replace("<!--PREFERENCES-->", () => read("studio/preferences.html"))
  .replace("<!--SCENE-->", () => read("studio/night.svg"))
  .replace("<!--EXAMPLE-->", () => read("examples/hoshi.kara.lrc").replace(/<\/script/gi, "<\\/script"))
  .replace("/*PROGRAM*/", () => read("_build/js/release/build/studio/studio.js").replace(/<\/script/gi, "<\\/script"));
writeFileSync("_build/MoonKara.html", output);
console.log("_build/MoonKara.html " + (bundled ? "(local CTC enabled)" : "(lite)"));
