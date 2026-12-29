// Optional browser regression. Chromium runs offline in a fresh profile.
// Never touch the user's actual browser storage or a real project file.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";

const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);
const browser = await chromium.launch(executablePath ? { executablePath } : { channel: "chrome" });

try {
  const page = await browser.newPage({ offline: true });
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("request", r => { if (/^https?:/.test(r.url())) errors.push("Unexpected remote request"); });
  let confirm = true;
  page.on("dialog", d => confirm ? d.accept() : d.dismiss());
  const click = id => page.click("#" + id);
  const select = (id, option) => page.selectOption("#" + id, option);
  const open = () => click("project");
  const read = () => page.evaluate(() => localStorage.getItem("MoonKara.v1:" + location.pathname));
  const importFile = async data => {
    const [input] = await Promise.all([page.waitForEvent("filechooser"), click("sessionImport")]);
    await input.setFiles({ name: "test.json", mimeType: "application/json", buffer: Buffer.from(JSON.stringify(data)) });
  };

  await page.goto(new URL("../_build/MoonKara.html", import.meta.url).href);
  assert.equal(await read(), null, "The sample alone must not create a draft");
  await click("source");
  await page.fill("#input", "[00:00.000]<00:00.350>星<00:00.710>の<00:01.030>帰り道<00:01.780>\n[00:02]明日へ");
  await click("update");
  await select("language", "ja");
  await click("plainOpen");
  const draft = "夏の夜\n海の音";
  await page.fill("#plainInput", draft);
  await click("speechClose");
  await click("preferences");
  await select("prefsGuide", "hiragana");
  await select("prefsPlacement", "below");
  await select("prefsAnchor", "9");
  await select("prefsEffect", "focus");
  await page.fill("#prefsDictionary", "明日\tあす");
  await click("prefsApply");
  await page.locator(".piece").nth(1).click();
  await open();
  const [download] = await Promise.all([page.waitForEvent("download"), click("sessionExport")]);
  const original = JSON.parse(readFileSync(await download.path(), "utf8"));
  assert.deepEqual(JSON.parse(await read()), original);
  assert.equal(original.plain, draft);
  assert.equal(original.style.anchor, 9);
  assert.equal(original.ms, 710);

  await page.reload();
  await page.waitForSelector("#sessionPanel");
  assert.equal(await page.inputValue("#language"), "ja");
  await click("sessionRestore");
  assert.equal(await page.getAttribute("#picture","data-anchor"), "9");
  assert.equal(await page.inputValue("#start"), "710");
  assert.match(await page.textContent("#notice"), /音声/);
  await click("plainOpen");
  assert.equal(await page.inputValue("#plainInput"), draft);
  await click("speechClose");
  await click("preferences");
  assert.equal(await page.inputValue("#prefsPlacement"), "below");
  assert.equal(await page.inputValue("#prefsAnchor"), "9");
  assert.equal(await page.inputValue("#prefsEffect"), "focus");
  assert.equal(await page.inputValue("#prefsDictionary"), "明日\tあす");
  await click("prefsCancel");

  await select("language", "en");
  await open();
  const before = await read();
  await importFile({ ...original, row: -1 });
  await page.waitForFunction(() => document.getElementById("sessionError").textContent.length > 0);
  assert.equal(await read(), before);
  await importFile(original);
  await page.waitForSelector("#sessionPanel", { state: "hidden" });
  assert.deepEqual(JSON.parse(await read()), original);
  assert(await page.isDisabled("#undo"));

  // Local diagnostics are track-specific and survive loading media.
  const withFlags={...original, evidence:{weak:[[0,1]],estimated:[]}};
  await open();
  await importFile(withFlags);
  await page.waitForSelector("#sessionPanel",{state:"hidden"});
  await click("reviewOpen");
  await select("reviewFilter","ctc");
  assert.equal(await page.locator("#reviewList button").count(),1);
  await click("reviewClose");
  const [chooser]=await Promise.all([page.waitForEvent("filechooser"),click("load")]);
  await chooser.setFiles(join("examples","ramune","ramune.mp3"));
  await page.waitForFunction(()=>document.getElementById("media").readyState>=2);
  await click("reviewOpen");
  await select("reviewFilter","ctc");
  assert.equal(await page.locator("#reviewList button").count(),1);
  await click("reviewClose");
  await open();
  await importFile({...original,evidence:{weak:[[0,80]],estimated:[]}});
  await page.waitForFunction(()=>document.getElementById("sessionError").textContent.length>0);
  assert.deepEqual(JSON.parse(await read()).evidence,withFlags.evidence);
  await importFile(original);
  await page.waitForSelector("#sessionPanel",{state:"hidden"});

  // Dismissing recovery must protect the previous work, even after an edit.
  await page.reload();
  await click("sessionClose");
  await select("language", "zh");
  assert.deepEqual(JSON.parse(await read()), original);
  await open();
  confirm = false;
  await click("sessionClear");
  assert.deepEqual(JSON.parse(await read()), original);
  confirm = true;
  await click("sessionClear");
  await page.reload();
  assert.equal(await read(), null);
  assert(!await page.isVisible("#sessionPanel"));

  await select("language", "ja");
  await page.evaluate(() => localStorage.setItem("MoonKara.v1:" + location.pathname, "broken"));
  await select("language", "en");
  assert.equal(await read(), "broken", "Do not overwrite storage changed by another tab");
  await open();
  assert(await page.isDisabled("#sessionRestore"));
  await click("sessionKeep");
  assert.equal(JSON.parse(await read()).language, "en");
  await click("sessionClose");
  await page.evaluate(() => {
    Storage.prototype.setItem = () => { throw new DOMException("Storage full", "QuotaExceededError"); };
  });
  await select("language", "zh");
  assert.match(await page.textContent("#notice"), /保存失败/);
  await open();
  assert.match(await page.textContent("#sessionError"), /保存失败/);
  assert.deepEqual(errors, []);
  console.log("MoonKara project export, recovery and conflict checks passed.");
} finally {
  await browser.close();
}
