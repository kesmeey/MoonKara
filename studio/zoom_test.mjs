// Optional offline browser regression. Use the same playwright-core installation
// as studio/evaluate.mjs. The audio and Japanese lyrics are generated locally.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { join } from "node:path";
const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);

function fixture() {
  const wav = Buffer.alloc(44 + 12000 * 32);
  wav.write("RIFF");
  wav.write("WAVEfmt ", 8);
  wav.write("data", 36);
  for (const [i, n] of [[4, wav.length - 8], [16, 16], [24, 16000], [28, 32000], [40, wav.length - 44]]) wav.writeUInt32LE(n, i);
  for (const [i, n] of [[20, 1], [22, 1], [32, 2], [34, 16]]) wav.writeUInt16LE(n, i);
  for (let i = 0; i < (wav.length - 44) / 2; i++) {
    const gain = (i % 32000) * 0.5;
    wav.writeInt16LE(Math.round(Math.sin(i * Math.PI / 40) * gain), 44 + 2 * i);
  }
  return { name: "夜空.wav", mimeType: "audio/wav", buffer: wav };
}

const browser = await chromium.launch(executablePath ? { executablePath } : { channel: "chrome" });
try {
  const page = await browser.newPage({ offline: true, hasTouch: true, viewport: { width: 1366, height: 960 } });
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  page.on("request", r => { if (/^https?:/.test(r.url())) errors.push("Unexpected remote request"); });
  page.setDefaultTimeout(5000);
  const click = id => page.click("#" + id);
  const value = id => page.inputValue("#" + id);
  const current = () => page.textContent("#current");
  const view = () => page.locator("#tlSlide").getAttribute("aria-valuetext");
  const read = async () => {
    await click("source");
    const text = await value("input");
    await click("close");
    return text;
  };
  const seek = ms => page.locator("#seek").evaluate((el, t) => {
    el.value = String(t);
    el.dispatchEvent(new Event("input"));
  }, ms);
  const track = page.locator("#tlTrack");
  const edge = id => page.locator("#tlEdge" + id);
  await page.goto(new URL("../_build/MoonKara.html", import.meta.url).href);
  await click("source");
  await page.fill("#input",
    "[00:00]<00:00>夜<00:02>空<00:02.960>に<00:03>小<00:03.015>さ<00:03.150>な<00:05>星<00:06>\n" +
    "[00:06]きょう\n[00:08]あした");
  await click("update");
  const original = await read();
  const [chooser] = await Promise.all([page.waitForEvent("filechooser"), click("load")]);
  await chooser.setFiles(fixture());
  await page.waitForSelector("#tlWave");
  await seek(3000);
  await click("tlZoomIn");
  await track.press("+");
  await track.press("+");
  assert.equal(await page.textContent("#tlZoomReset"), "8×");
  assert.equal(await view(), "00:02.594 – 00:03.407");
  assert.equal(await edge(0).count(), 0, "Off-screen handles should not receive keyboard focus");
  assert(await edge(3).isVisible());
  assert((await edge(4).boundingBox()).x - (await edge(3).boundingBox()).x > 18);
  const start = await current();
  const canvas = () => page.locator("#tlWave").evaluate(c => c.toDataURL());
  const beforePan = await canvas();
  await click("tlPanRight");
  assert.notEqual(await canvas(), beforePan);
  assert.equal(await current(), start);
  await track.press("PageUp");
  assert.equal(await view(), "00:02.594 – 00:03.407");
  await page.locator("#tlSlide").press("End");
  assert(await page.isDisabled("#tlPanRight"));
  await page.locator("#tlSlide").press("Home");
  assert(await page.isDisabled("#tlPanLeft"));
  const box = await track.boundingBox();
  await page.mouse.move(box.x + box.width * 0.7, box.y + 12);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.3, box.y + 12, { steps: 6 });
  await page.mouse.up();
  assert(Number(await value("tlSlide")) > 200, "Swipe did not move the window");
  assert.equal(await current(), start, "Pan must not seek");
  assert.equal(await read(), original, "Pan and zoom must not edit the song");
  await click("reviewOpen");
  await page.selectOption("#reviewFilter", "timing");
  await page.locator("#reviewList button").filter({ hasText: "15 ms" }).click();
  assert.equal(await value("start"), "3000", "A review finding must reveal its unit, even after panning away");
  assert(await edge(3).isVisible() && await edge(4).isVisible());
  await edge(4).press("Shift+ArrowLeft");
  assert.equal(await read(), original, "A 15 ms imported unit cannot be shortened");
  await edge(4).press("ArrowRight");
  assert.equal(await value("start"), "3025");
  await click("undo");
  assert.equal(await read(), original);
  const line = await edge(4).boundingBox();
  await page.mouse.move(line.x + line.width / 2, line.y + 14);
  await page.mouse.down();
  await page.mouse.move(line.x + line.width / 2 + box.width * 0.04, line.y + 14);
  await page.mouse.up();
  assert(Math.abs(Number(await value("start")) - 3048) <= 1, "Drag must use zoomed ms per pixel");
  await click("undo");
  assert.equal(await read(), original);

  await seek(0);
  await click("play");
  await page.waitForFunction(() => Number(document.querySelector("#tlSlide").value) > 0);
  await click("tlPanRight");
  assert.equal(await page.getAttribute("#tlFollow", "aria-pressed"), "false");
  await click("tlFollow");
  assert.equal(await page.getAttribute("#tlFollow", "aria-pressed"), "true");
  await click("play");
  await click("loopLine");
  await seek(5800);
  await page.waitForFunction(() => Number(document.querySelector("#seek").value) < 1000);
  assert.equal(await page.getAttribute("#loopLine", "aria-pressed"), "true");
  assert.equal(await value("tlSlide"), "0", "The loop should return to the first window");
  await click("play");
  await click("loopLine");
  await click("next");
  assert.match(await view(), /00:06\./);
  await click("tlPunch");
  await seek(6700);
  await click("tlZoomOut");
  await track.press("t");
  assert.equal(await page.locator(".piece").count(), 2, "Zoom must preserve unfinished taps");
  await click("undo");
  assert.equal(await read(), original);

  await page.setViewportSize({ width: 360, height: 800 });
  for (const lang of ["ja", "en", "zh"]) {
    await page.selectOption("#language", lang);
    assert(await page.locator(".tlPanel").evaluate(el => el.scrollWidth <= el.clientWidth + 1));
    for (const [button, panel, close] of [
      ["reviewOpen", "reviewDialog", "reviewClose"],
      ["rangeOpen", "speech", "speechClose"],
    ]) {
      await click(button);
      assert(await page.locator("#" + panel).evaluate(el => el.scrollWidth <= el.clientWidth + 1),
        panel + " overflows in " + lang);
      await click(close);
    }
  }
  await click("tlPanRight");
  const beforeTouch = await current();
  const touchBox = await track.boundingBox();
  const cdp = await page.context().newCDPSession(page);
  const touch = (type, fraction) => cdp.send("Input.dispatchTouchEvent", {
    type, touchPoints: type === "touchEnd" ? [] : [
      { x: touchBox.x + touchBox.width * fraction, y: touchBox.y + 10 }
    ]
  });
  const panBefore = Number(await value("tlSlide"));
  await touch("touchStart", 0.8);
  await touch("touchMove", 0.3);
  await touch("touchEnd");
  await cdp.detach();
  assert(Number(await value("tlSlide")) > panBefore, "Touch swipe must pan the zoomed track");
  assert.equal(await current(), beforeTouch, "A swipe must not seek");
  await page.touchscreen.tap(touchBox.x + touchBox.width / 2, touchBox.y + 10);
  assert.notEqual(await current(), beforeTouch);
  await click("tlZoomReset");
  assert(await page.isHidden("#tlPan"));
  assert.equal(await page.textContent("#tlZoomReset"), "1×");
  await track.press("+");
  await track.press("0");
  assert.equal(await page.textContent("#tlZoomReset"), "1×");
  assert.deepEqual(errors, []);
  console.log("Timeline zoom, pan, playback, timing edits and mobile layout passed.");
} finally {
  await browser.close();
}
