// End-to-end regression for the actual offline editor, with no external media.
import assert from "node:assert/strict";
import {createRequire} from "node:module";
import {readFileSync, writeFileSync} from "node:fs";
import {join} from "node:path";
const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);
const browser = await chromium.launch(executablePath ? { executablePath } : { channel: "chrome" });
try {
  const page = await browser.newPage({offline:true,viewport:{width:1340,height:990}});
  const errors = [];
  page.on("pageerror", e=>errors.push(e.message));
  page.on("request", r=>{ if (/^https?:/.test(r.url())) errors.push("Network request"); });
  let approve = false;
  page.on("dialog", d=>approve ? d.accept() : d.dismiss());
  const click=id=>page.click("#"+id);
  page.setDefaultTimeout(6000);
  const fill=(id,s)=>page.fill("#"+id,s);
  const select=(id,s)=>page.selectOption("#"+id,s);
  const read=async id=>{
    const [download]=await Promise.all([page.waitForEvent("download"),click(id)]);
    return readFileSync(await download.path(),"utf8");
  };
  const project=async()=>{
    await click("project");
    const mix=JSON.parse(await read("sessionExport"));
    await click("sessionClose");
    return mix;
  };
  await page.goto(new URL("../_build/MoonKara.html",import.meta.url).href);
  const shot = name=>page.screenshot({path:join("_build",name+".png"),fullPage:true});
  const seek=ms=>page.locator("#seek").evaluate((el,t)=>{
    el.value=String(t);el.dispatchEvent(new Event("input"));
  },ms);
  const pick=async(id,path)=>{
    const [input]=await Promise.all([page.waitForEvent("filechooser"),click(id)]);
    await input.setFiles(path);
  };
  const raw="[00:03]<00:03>明日<00:03.8>も<00:04>明日<00:05>\n[00:05]<00:05>明日<00:05.6>も<00:06>明日<00:07>\n[00:07]<00:07>明日<00:07.1>も<00:07.2>明日<00:09>";
  await click("source"); await fill("input",raw);await click("update");
  await click("preferences");
  await select("prefsGuide","dual");
  await fill("prefsDictionary","明日\tあした");
  await click("effectsLabel");
  await fill("prefsRim","2");await page.check("#countOn");await page.check("#alternateOn");
  await page.check("#gradientOn");await page.check("#middleOn");
  await fill("prefsMiddle","#ee78cc");
  await click("prefsApply");
  await seek(1100);assert.equal(await page.textContent("#countDots"),"●●●●");
  await seek(2650);assert.equal(await page.textContent("#countDots"),"●");
  await seek(3520);
  const lyrics=await read("lrc");
  await click("lineTools");
  await page.locator("#linePhrase").evaluate(el=>{el.setSelectionRange(3,5);el.dispatchEvent(new Event("select"))});
  await fill("pinKana","あす");
  await click("pinApply");
  const rt=()=>page.locator("#captions .lanePair > span:first-child rt").allTextContents();
  assert.deepEqual(await rt(),["あした","あす"]);
  assert((await page.textContent("#captions .guide")).includes("asu"));
  assert.equal(await page.locator("#captions .lanePair .readingPair").count(),2);
  assert.equal(lyrics,await read("lrc"));
  await shot("production-dual");
  await click("lineTools");
  await fill("pinKana","みらい"); await click("pinAll");
  assert.deepEqual(await rt(),["みらい","あす"]);
  await click("undo");
  assert.deepEqual(await rt(),["あした","あす"]);
  const ass=await read("ass");
  for(const token of ["● ● ● ●","\\pos(","\\bord6","\\1c&H00CC78EE&","あす","asu"]) assert(ass.includes(token),token);
  await click("lineTools"); await click("lockRow");
  let data=await project();
  assert.deepEqual(data.notes.locked,[0]);assert.equal(data.notes.pins[0].at,3);
  assert.equal(data.style.middle,"#EE78CC");assert.equal(data.style.rim,2);
  await fill("offset","200"); await click("shift");
  assert.equal(lyrics,await read("lrc"));
  await page.locator("#lines button").nth(2).click();
  await click("lineTools");await click("useRepeat");
  const updated=await read("lrc");
  assert.notEqual(updated,lyrics);assert(updated.includes("<00:07.600>も"));
  await click("undo");assert.equal(await read("lrc"),lyrics);
  await click("outputTools");
  const srt=await read("saveSrt"),vtt=await read("saveVtt");
  assert(srt.includes("00:00:03,000 --> 00:00:05,000"));
  assert(vtt.startsWith("WEBVTT") && vtt.includes("00:00:03.000 --> 00:00:05.000"));
  writeFileSync("_build/production.moonkara.json",await read("saveMix"));
  writeFileSync("_build/production.ass",ass);
  await click("outputClose");
  await page.reload();
  await click("sessionRestore");
  await seek(3520);
  assert.deepEqual(await rt(),["あした","あす"]);
  assert.deepEqual((await project()).notes,data.notes);
  await pick("load","examples/ramune/ramune.mp3");
  await page.waitForFunction(()=>document.querySelector("#media").readyState>=2);
  await click("outputTools");
  await pick("compareOpen","examples/ramune/ramune.mp3");
  await page.waitForFunction(()=>document.querySelectorAll("#compareBars div").length===7);
  assert.equal(await page.locator("#compareBars strong").first().textContent(),"0 ms");
  await shot("production-sync");
  await click("visualAudit");
  assert((await page.textContent("#compareStatus")).includes("audit"));
  await click("outputClose");
  await page.setViewportSize({width:375,height:820});
  for(const lang of ["zh","ja","en"]){
    await select("language",lang);
    for(const [button,dialog,close] of [["outputTools","outputPanel","outputClose"],["lineTools","linePanel","lineClose"],["preferences","prefs","prefsCancel"]]){
      await click(button);
      assert(await page.locator("#"+dialog).evaluate(el=>el.scrollWidth<=el.clientWidth+1),lang+" "+dialog);
      await click(close);
    }
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=window.innerWidth+1),lang+" overflowing");
  }
  assert.deepEqual(errors,[]);
  console.log("Local readings, locks, repeat transfer, dual guides, export, audio comparison and mobile layout passed.");
} finally {await browser.close()}
