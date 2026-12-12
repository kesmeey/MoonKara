// Package the compiled MoonBit entry point, styles and Japanese fixture for file://.
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

process.chdir(fileURLToPath(new URL("../", import.meta.url)));
execFileSync("moon", ["build", "studio", "--target", "js", "--release", "--deny-warn"], { stdio: "inherit" });
const read = path => readFileSync(path, "utf8");
const dir = ".tools/acoustic/package/dist/";
function asset(filename, expected) {
  const data = readFileSync(dir + filename);
  if (createHash("sha256").update(data).digest("hex") !== expected) throw Error("Invalid runtime asset: " + filename);
  return data.toString("base64");
}
const bundled = !process.argv.includes("--lite") && existsSync(dir + "ort.wasm.bundle.min.mjs");
const loader = bundled ? asset("ort-wasm-simd-threaded.mjs", "30dd851d9c00622940500f71ddd2ff8820c5cb65270816080175b958705385a8") : "";
const runtime = bundled ? asset("ort.wasm.bundle.min.mjs", "e53392ea5f0e654acf1866c16564b340661ed5d238f692c3c2bd40b940f924a2") : "";
const wasm = bundled ? asset("ort-wasm-simd-threaded.wasm", "71aef04959c5c1b6de461b6538e2058e306610034a85aad2742d0c7fd4533fe4") : "";
const output = read("studio/index.html")
  .replace("<!--ORT_LICENSE-->", () => bundled ? "<!-- ONNX Runtime Web 1.22.0\n" + read("studio/onnxruntime.LICENSE.txt") + "-->" : "")
  .replace("/*WORKER*/", () => read("studio/inference.mjs"))
  .replace("/*RUNTIME*/", () => runtime)
  .replace("/*LOADER*/", () => loader)
  .replace("/*WASM*/", () => wasm)
  .replace("/*STYLES*/", () => read("studio/style.css") + "\n" + read("studio/preferences.css"))
  .replace("<!--PREFERENCES-->", () => read("studio/preferences.html"))
  .replace("<!--SCENE-->", () => read("studio/night.svg"))
  .replace("<!--EXAMPLE-->", () => read("examples/hoshi.kara.lrc").replace(/<\/script/gi, "<\\/script"))
  .replace("/*PROGRAM*/", () => read("_build/js/release/build/studio/studio.js").replace(/<\/script/gi, "<\\/script"));
writeFileSync("_build/MoonKara.html", output);
console.log("_build/MoonKara.html " + (bundled ? "(local CTC enabled)" : "(lite)"));
