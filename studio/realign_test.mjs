// Optional real-model test. Supply an enhanced Japanese LRC (at least three
// lines) and matching audio. No file is changed. Requires the full editor.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { parseArgs } from "node:util";

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: { speech: { type: "boolean" } },
});
if (positionals.length !== 2) throw Error("Usage: node studio/realign_test.mjs reference.kara.lrc audio.wav [--speech]");
const rows = readFileSync(positionals[0], "utf8").trim().split(/\r?\n/);
assert(rows.length >= 3, "At least three lines required");
const plain = row => row.replace(/^\[[^\]]+\]/, "").replace(/<\d+:\d+\.\d+>/g, "");
const last = Math.min(3, rows.length - 1);
for (let i = 1; i < last; i++) {
  const row = rows[i];
  const stamps = row.match(/<\d+:\d+\.\d+>/g);
  assert(stamps?.length >= 3, "Include at least two timed units per selected line");
  // Deliberately collapse the selected lines to one mark each.
  rows[i] = row.slice(0, row.indexOf("<")) + stamps[0] + plain(row) + stamps.at(-1);
}
const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);
const browser = await chromium.launch(executablePath ? { executablePath } : { channel: "chrome" });
try {
  const page = await browser.newPage({ offline: true });
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("request", r => { if (/^https?:/.test(r.url())) errors.push("Unexpected network access"); });
  const click = id => page.click("#" + id);
  const pick = async (id, path) => {
    const [chooser] = await Promise.all([page.waitForEvent("filechooser"), click(id)]);
    await chooser.setFiles(resolve(path));
  };
  const source = async () => {
    await click("source");
    const text = await page.inputValue("#input");
    await click("close");
    return text.trim().split(/\r?\n/);
  };
  await page.goto(new URL("../_build/MoonKara.html", import.meta.url).href);
  await click("source");
  await page.fill("#input", rows.join("\n"));
  await click("update");
  assert(!await page.isVisible("#raw"), await page.textContent("#rawError"));
  const original = await source();
  await pick("load", positionals[1]);
  await page.waitForSelector("#tlWave");
  await page.locator(".line").nth(1).click();
  const select = async () => {
    await click("rangeOpen");
    assert.equal(await page.inputValue("#rangeFirst"), "2");
    await page.fill("#rangeLast", String(last));
    await pick("model", "models/" + (values.speech ? "kaiwa-kana-ctc.onnx" : "nextfire-ja.onnx"));
    await page.waitForFunction(() => !document.getElementById("model").disabled, null, { timeout: 120000 });
    assert(await page.isEnabled("#rangeRun"), await page.textContent("#speechStatus"));
  };
  await select();
  const end = await page.inputValue("#rangeUntil");
  await page.fill("#rangeUntil", "0");
  assert(await page.isDisabled("#rangeRun"));
  await click("rangeReset");
  assert.equal(await page.inputValue("#rangeUntil"), end);
  await click("rangeRun");
  assert(await page.isDisabled("#rangeFirst"));
  await click("speechClose");
  assert.deepEqual(await source(), original, "Cancellation committed a partial result");
  await select();
  await click("rangeRun");
  await page.waitForFunction(() => !document.getElementById("model").disabled, null, { timeout: 600000 });
  assert(!await page.isVisible("#speech"), await page.textContent("#speechStatus"));
  const actual = await source();
  assert.deepEqual(actual.map(plain), original.map(plain), "Lyrics changed");
  assert.equal(actual[0], original[0]);
  assert.deepEqual(actual.slice(last), original.slice(last));
  for (let i = 1; i < last; i++) assert.notEqual(actual[i], original[i], "No new word timing");
  const flagged = await page.locator(".piece.flagged").count();
  await click("undo");
  assert.deepEqual(await source(), original, "Undo was not atomic");
  assert.deepEqual(errors, []);
  console.log("Realigned lines 2–" + last + " out of " + actual.length + ". Outside lines, text, cancel and undo passed. Selected line flags: " + flagged);
} finally {
  await browser.close();
}
