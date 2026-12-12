// Offline video and subtitle placement regression. The test files are locally
// generated color patterns and tones. No downloaded model or media is used.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmdirSync, unlinkSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);
const build = new URL("../_build/", import.meta.url);
const temp = mkdtempSync(fileURLToPath(new URL("movie-", build)));
const paths = [];
function fixture(name, size, sound = true) {
  const file = join(temp, name);
  const input = ["-f", "lavfi", "-i", "sine=frequency=440:duration=5"];
  const args = ["-hide_banner", "-loglevel", "error", "-nostdin", "-n"];
  if (size) args.push("-f", "lavfi", "-i", "testsrc2=s=" + size + ":r=25:d=5");
  if (sound) args.push(...input);
  if (size) args.push("-c:v", "libx264", "-g", "25", "-preset", "ultrafast", "-c:a", "aac");
  paths.push(file);
  execFileSync(process.env.MOONKARA_FFMPEG || "ffmpeg", [...args, file], { windowsHide: true });
  return file;
}
let browser;
try {
  const wide = fixture("星の帰り道.mp4", "640x360");
  const tall = fixture("縦.mp4", "216x384");
  const silent = fixture("無音.mp4", "320x180", false);
  const sound = fixture("星.wav");
  browser = await chromium.launch(executablePath ? { executablePath } : { channel: "chrome" });
  const page = await browser.newPage({offline:true, viewport:{width:1366, height:960}});
  page.setDefaultTimeout(9000);
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("request", r => { if (/^https?:/.test(r.url())) errors.push("Unexpected remote request"); });
  const click = id => page.click("#" + id);
  const anchor = () => page.getAttribute("#picture","data-anchor");
  const seek = ms => page.locator("#seek").evaluate((el, t) => {
    el.value = String(t);
    el.dispatchEvent(new Event("input"));
  }, ms);
  const pick = async path => {
    const [chooser] = await Promise.all([page.waitForEvent("filechooser"), click("load")]);
    await chooser.setFiles(path);
    await page.waitForFunction(() => !document.getElementById("load").hasAttribute("aria-busy"));
  };
  const at = ms => page.waitForFunction(t => {
    const v = document.getElementById("movie");
    return v.readyState >= 2 && !v.seeking && Math.abs(v.currentTime * 1000 - t) < 35;
  }, ms);
  const aligned = () => page.waitForFunction(() => {
    const v = document.getElementById("movie"), a = document.getElementById("media");
    return a.currentTime > .4 && !a.paused && !v.paused && !v.seeking &&
      Math.abs(v.currentTime - a.currentTime) < .12;
  });
  const box = id => page.locator("#"+id).boundingBox();
  const checkFrame = async ratio => {
    const frame = await box("picture"), scene = await box("scene");
    assert(Math.abs(frame.width/frame.height - ratio) < .01, JSON.stringify(frame));
    assert(frame.width <= scene.width+1 && frame.height <= scene.height+1);
    assert(Math.abs(frame.x*2+frame.width-scene.x*2-scene.width) < 1);
    assert(Math.abs(frame.y*2+frame.height-scene.y*2-scene.height) < 1);
  };
  await page.goto(new URL("MoonKara.html", build).href);
  assert(await page.isHidden("#movieToggle"));
  await click("source");
  await page.fill("#input", "[00:00.000]<00:00.250>星<00:00.710>の<00:01.030>帰り道<00:02.000>\n[00:02.000]あした");
  await click("update");
  await pick(wide);
  await page.waitForSelector("#movie");
  await seek(710);
  await at(710);
  await checkFrame(16/9);
  assert(await page.locator("#movie").evaluate(v => v.paused && v.muted));
  await click("anchorToggle");
  await page.hover("#place9");
  assert.equal(await anchor(), "9");
  await page.keyboard.press("Escape");
  assert.equal(await anchor(), "2");
  assert(await page.isHidden("#anchorGrid"));
  for (const i of [7,8,9,4,5,6,1,2,3]) {
    await click("anchorToggle");
    await click("place"+i);
    assert.equal(await anchor(), String(i));
    const frame = await box("picture"), cap = await box("captions");
    const line = await page.locator("#captions .sweep").first().boundingBox();
    const y = (cap.y + cap.height/2 - frame.y)/frame.height;
    assert(i >= 7 ? y < .25 : i <= 3 ? y > .75 : Math.abs(y-.5) < .01);
    const x = (line.x-frame.x)/frame.width;
    assert(i % 3 === 1 ? x < .15 : i % 3 === 0 ? x > .6 : x > .25 && x < .5);
  }
  await click("preferences");
  assert.equal(await page.inputValue("#prefsAnchor"),"3");
  await click("presetSakura");
  assert.equal(await page.inputValue("#prefsAnchor"),"3");
  await page.selectOption("#prefsAnchor","8");
  await click("prefsApply");
  assert.equal(await anchor(),"8");
  const [download] = await Promise.all([page.waitForEvent("download"),click("ass")]);
  const ass = readFileSync(await download.path(),"utf8");
  assert.equal(ass.split("\n").filter(s => /^Style: (Default|Karaoke),.*?,8,80,80,72,1/.test(s)).length, 2);
  await click("play");
  await aligned();
  await seek(2320);
  await aligned();
  await click("movieToggle");
  assert(await page.isHidden("#movie"));
  assert(await page.locator("#movie").evaluate(v => v.paused));
  await click("movieToggle");
  await aligned();
  await click("play");
  await page.locator(".line").first().click();
  await at(0);
  await click("loopLine");
  await seek(1850);
  await page.waitForFunction(() => Number(document.getElementById("seek").value) < 600);
  await aligned();
  await click("play");
  await click("loopLine");
  const before = await page.getAttribute("#movie","src");
  await pick(silent);
  await page.waitForSelector("#notice");
  assert.equal(await page.getAttribute("#movie","src"),before,"Rejected video displaced valid media");
  await pick(tall);
  await seek(900);
  await at(900);
  await checkFrame(9/16);
  assert.notEqual(await page.getAttribute("#movie","src"),before);
  await page.setViewportSize({width:360,height:800});
  for (const lang of ["zh","ja","en"]) {
    await page.selectOption("#language",lang);
    await checkFrame(9/16);
    assert(await page.locator(".previewTools").evaluate(el => el.scrollWidth <= el.clientWidth+1));
    await click("anchorToggle");
    await click("place5");
    assert.equal(await anchor(), "5");
  }
  await pick(sound);
  assert(await page.isHidden("#movieToggle"));
  assert.equal(await page.getAttribute("#movie","src"), null);
  await pick(wide);
  await page.waitForSelector("#movie");
  await click("detach");
  assert.equal(await page.getAttribute("#movie","src"), null);
  assert(await page.isHidden("#movieToggle"));
  assert.deepEqual(errors,[]);
  console.log("Video sync, looping, media replacement, portrait layout and ASS position passed.");
} finally {
  await browser?.close();
  for (const path of paths) {
    try { unlinkSync(path); } catch (e) { if (e.code !== "ENOENT") throw e; }
  }
  rmdirSync(temp);
}
