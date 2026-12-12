// Optional local integration test. Use a hand-timed, canonical MoonKara LRC
// as ground truth. --plain withholds all timestamps, including line anchors.
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { parseArgs } from "node:util";
import assert from "node:assert/strict";

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: { split: { type: "boolean" }, speech: { type: "boolean" }, plain: { type: "boolean" } },
});
if (positionals.length !== 2) throw Error("Usage: node studio/evaluate.mjs reference.kara.lrc audio.wav [--plain] [--split] [--speech]");
const [reference, audio] = positionals.map(p => resolve(p));
const model = values.speech ? "kaiwa-kana-ctc.onnx" : "nextfire-ja.onnx";
const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);

function parse(text) {
  return text.trim().split(/\r?\n/).map((line, i) => {
    const anchor = line.match(/^\[\d+:\d{2}\.\d{3}\]/)?.[0];
    const units = Array.from(line.matchAll(/<(\d+):(\d\d)\.(\d{3})>([^<]+)/g),
      ([, m, s, ms, text]) => ({ ms: (Number(m) * 60 + Number(s)) * 1000 + Number(ms), text }));
    const plain = line.replace(/<\d+:\d\d\.\d{3}>/g, "");
    assert(anchor && units.length && /<\d+:\d\d\.\d{3}>$/.test(line) &&
      plain === anchor + units.map(u => u.text).join(""), "Expected a fully timed line " + (i + 1));
    return { plain, units };
  });
}

const expected = parse(readFileSync(reference, "utf8"));
const browser = await chromium.launch(executablePath ? { executablePath } : { channel: "chrome" });
try {
  const page = await browser.newPage({ offline: true });
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("request", r => { if (/^https?:/.test(r.url())) errors.push("Unexpected remote request"); });
  const click = id => page.click("#" + id);
  const status = id => page.textContent("#" + id);
  const pick = async (id, files) => {
    const [chooser] = await Promise.all([page.waitForEvent("filechooser"), click(id)]);
    await chooser.setFiles(files);
  };
  await page.goto(new URL("../_build/MoonKara.html", import.meta.url).href);
  if (!values.plain) {
    await click("source");
    await page.fill("#input", expected.map(row => row.plain).join("\n"));
    await click("update");
    assert(!await page.isVisible("#raw"), await status("rawError"));
  }
  await click("source");
  const original = await page.inputValue("#input");
  await click("close");
  await pick("load", audio);
  await page.waitForFunction(() => !document.getElementById("tlWave").hidden);
  assert(await page.isVisible("#tlWave"), "Waveform not visible");
  if (values.split) {
    await click("stems");
    assert(await page.isEnabled("#splitChoose"), await status("splitStatus"));
    await pick("splitChoose", ["models/spleeter/vocals.onnx", "models/spleeter/accompaniment.onnx"]);
    await page.waitForFunction(() => !document.getElementById("splitResults").hidden ||
      !document.getElementById("splitChoose").disabled, null, { timeout: 600000 });
    assert(await page.isVisible("#splitResults"), await status("splitStatus"));
    await click("stemVoice");
    assert.equal(await status("wavName"), "vocals.wav");
  }
  if (values.plain) {
    await click("plainOpen");
    await page.fill("#plainInput", expected.map(row => row.units.map(u => u.text).join("")).join("\n"));
  } else {
    await click("acoustic");
  }
  assert(await page.isEnabled("#model"), await status("speechStatus"));
  await pick("model", "models/" + model);
  await page.waitForFunction(() => !document.getElementById("model").disabled, null, { timeout: 120000 });
  const action = values.plain ? "runPlain" : "allLines";
  assert(await page.isEnabled("#" + action), await status("speechStatus"));
  await click(action);
  await page.waitForFunction(() => !document.getElementById("model").disabled, null, { timeout: 600000 });
  if (values.plain) {
    assert(!await page.isVisible("#speech"), await status("speechStatus"));
  } else {
    assert.match(await status("speechStatus"), new RegExp("^完成 " + expected.length + " 行"));
    await click("speechClose");
  }
  await click("source");
  const actual = parse(await page.inputValue("#input"));
  assert.equal(actual.length, expected.length);
  const errorsMs = actual.flatMap(({ units }, i) => {
    const target = expected[i].units;
    assert.deepEqual(units.map(u => u.text), target.map(u => u.text), "Unit mismatch on line " + (i + 1));
    return units.map((u, j) => Math.abs(u.ms - target[j].ms));
  }).sort((a, b) => a - b);
  await click("close");
  await click("undo");
  await click("source");
  assert.equal(await page.inputValue("#input"), original, "Undo failed");
  assert.deepEqual(errors, []);
  const n = errorsMs.length;
  console.log(JSON.stringify({
    model, split: !!values.split, plain: !!values.plain, lines: actual.length, onsets: n,
    meanAbsoluteMs: errorsMs.reduce((a, b) => a + b) / n,
    medianAbsoluteMs: (errorsMs[Math.floor((n - 1) / 2)] + errorsMs[Math.floor(n / 2)]) / 2,
    maxAbsoluteMs: errorsMs.at(-1), within100ms: errorsMs.filter(e => e <= 100).length,
  }, null, 2));
} finally {
  await browser.close();
}
