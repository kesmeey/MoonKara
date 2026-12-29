// Exercise the actual file:// editor and worker on generated test signals.
// --model additionally exercises local singing inference on the original demo.
import { createRequire } from "node:module";
import { resolve, join } from "node:path";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);
const browser = await chromium.launch(executablePath ? {executablePath} : {channel:"chrome"});
const tone=(name,sec=9)=>{
  const n=Math.round(sec*16000);
  const buffer=Buffer.alloc(44+2*n);
  buffer.write("RIFF");buffer.write("WAVEfmt ",8);buffer.write("data",36);
  for(const [off,v] of [[4,buffer.length-8],[16,16],[24,16000],[28,32000],[40,n*2]])buffer.writeUInt32LE(v,off);
  for(const [off,v] of [[20,1],[22,1],[32,2],[34,16]])buffer.writeUInt16LE(v,off);
  for(let i=0;i<n;i++){
    const t=i/16000;
    const gain=(t>.3&&t<1.4)||(t>2&&t<4.7)||(t>5&&t<7.6)?1:0;
    buffer.writeInt16LE(Math.round(gain*15000*Math.sin(2*Math.PI*200*t)),44+2*i);
  }
  return {name,mimeType:"audio/wav",buffer};
};
try{
  const page=await browser.newPage({offline:true,viewport:{width:1312,height:1000}});
  page.setDefaultTimeout(15000);
  const errors=[];
  page.on("pageerror",e=>errors.push(e.message));
  page.on("request",r=>{if(/^https?:/.test(r.url()))errors.push("Network access")});
  page.on("dialog",d=>d.accept());
  const el=id=>page.locator("#"+id);
  const read=id=>el(id).textContent();
  const click=id=>el(id).click();
  const choose=async(id,files)=>{
    const [picker]=await Promise.all([page.waitForEvent("filechooser"),click(id)]);
    await picker.setFiles(files);
  };
  const download=async id=>{
    const [file]=await Promise.all([page.waitForEvent("download"),click(id)]);
    return readFileSync(await file.path());
  };
  const ready=()=>page.waitForFunction(()=>document.getElementById("liveProgress").hidden,null,{timeout:120000});
  const load=async file=>{
    await choose("load",file);
    await page.waitForFunction(()=>!document.getElementById("load").hasAttribute("aria-busy")&&document.getElementById("media").readyState>=2);
  };
  const go=()=>page.goto(new URL("../_build/MoonKara.html",import.meta.url).href);
  await go();
  await click("liveOpen");
  assert(await el("liveScan").isDisabled());
  await click("liveClose");
  await click("source");
  await el("input").fill("[00:02]星<00:04>\n[00:04]\n[00:05]空<00:07>\n[00:07]");
  await click("update");
  await click("lineTools");await click("lockRow");
  const baseline=await download("lrc");
  await load(tone("mix.wav"));
  await click("liveOpen");
  assert(await el("liveRun").isDisabled());
  await choose("liveLoadVoice",tone("wrong.wav",7));
  await page.waitForFunction(()=>document.getElementById("liveStatus").textContent.includes("150"));
  await choose("liveLoadVoice",tone("match.wav"));
  await page.waitForFunction(()=>document.getElementById("liveVoiceName").textContent==="match.wav");
  await click("liveScan");await ready();
  const raw=JSON.parse(await download("liveSave"));
  assert.equal(raw.tails.length,1);
  assert(!raw.events.some(e=>e.row<0&&e.start_ms>=4000),"Continuations (including locked notes) must not be labelled as audience");
  assert.equal(raw.tails[0].row,1);
  assert(raw.tails[0].crosses_stop&&Math.abs(raw.tails[0].end_ms-7600)<60);
  assert(raw.events.some(e=>e.row<0&&e.start_ms<=500&&e.end_ms>=1300));
  assert(!raw.events.some(e=>e.row<0&&e.start_ms>=7000),"Sustained note was double-counted as a crowd");
  assert(!JSON.stringify(raw).includes("match.wav"));
  assert(await el("liveApply").isDisabled());
  await click("liveTailsTab");
  for(const key of ['listenA','listenB']) {
    await page.locator('#liveList button[data-action="'+key+'"]').first().click();
    await page.waitForFunction(()=>document.getElementById('liveDialog').player?.currentTime>0);
    await click("liveStop");
  }
  await page.locator('[data-tail="0"]').check();
  assert(await el("liveApply").isEnabled());
  await click("liveApply");
  const after=await download("lrc");
  assert(after.toString().includes("星<00:04.000>"));
  assert(!after.equals(baseline));
  await click("undo");
  assert((await download("lrc")).equals(baseline));
  await click("liveOpen");
  await el("liveStrength").evaluate(input=>{input.value=50;input.dispatchEvent(new Event('input'))});
  await click("liveScan");await ready();
  const dry=await download("liveDrySave");
  assert.equal(dry.length,tone("a.wav").buffer.length);
  assert.equal(dry.toString("ascii",0,4),"RIFF");
  await click("liveDryPlay");
  assert(await el("liveStop").isVisible());
  await click("liveStop");
  assert.equal(JSON.parse(await download("liveSave")).dereverb,50);
  await click("liveEventsTab");
  await page.screenshot({path:resolve("_build/live-hints.png")});
  await page.locator('#liveList [data-action="jump"]').first().click();
  assert(!await el("liveDialog").isVisible());
  assert(Number(await el("seek").inputValue())<1500);
  await click("detach");await click("liveOpen");
  assert(await el("liveApply").isDisabled());
  assert(await el("liveSave").isDisabled());
  await click("liveClose");
  await page.setViewportSize({width:375,height:810});
  for(const lang of ["zh","ja","en"]){
    await el("language").selectOption(lang);await click("liveOpen");
    assert(await el("liveDialog").evaluate(e=>e.scrollWidth<=e.clientWidth+1),lang+" live overflow");
    await click("liveClose");
  }
  if(process.argv.includes("--model")){
    await page.setViewportSize({width:1366,height:1000});
    // Release the first row we protected in the scan fixture.
    await page.locator('#lines button').first().click();
    await click("lineTools");await click("lockRow");
    await choose("import",resolve("examples/ramune/ramune.kara.lrc"));
    await page.waitForFunction(()=>document.getElementById("lines").children.length===8);
    await load(resolve("examples/ramune/ramune.mp3"));
    const original=await download("lrc");
    await click("liveOpen");await click("liveSeparate");
    await choose("splitChoose",["vocals","accompaniment"].map(n=>resolve("models/spleeter/"+n+".onnx")));
    await page.waitForFunction(()=>!document.getElementById("splitResults").hidden,null,{timeout:120000});
    await click("splitClose");await click("liveOpen");
    assert.equal(await read("liveVoiceName"),"vocals.wav");
    await el("liveScope").selectOption("one");
    const model=resolve("models/nextfire-ja.onnx");
    await choose("liveModel",model);await ready();
    assert(await el("liveRun").isEnabled(),await read("liveStatus"));
    await click("liveRun");assert(await el("liveApply").isDisabled(),"Existing timings stay protected");
    await el("liveRedo").check();
    await click("liveRun");await click("liveCancel");
    assert(await el("liveApply").isDisabled());
    await click("liveClose");
    assert((await download("lrc")).equals(original));
    await click("liveOpen");await el("liveRedo").check();
    await choose("liveModel",model);await ready();
    await click("liveRun");await ready();
    const report=JSON.parse(await download("liveSave"));
    assert.equal(report.lines.length,1);
    const item=report.lines[0];assert.equal(item.row,0);
    assert(["mix","voice"].includes(item.choice),JSON.stringify(item));
    assert(item.mix_ms.length||item.voice_ms.length);
    const monitor=JSON.parse(await download("liveCompareSave"));
    assert.equal(monitor.tracks.length,2);
    assert.deepEqual(monitor.tracks.map(t=>t.session.style.anchor),[8,2]);
    const slot=page.locator('#liveList .liveProposal').first();
    await slot.locator('[data-action="none"]').click();
    assert(await el("liveApply").isDisabled());
    const selected=item.voice_ms.length?"voice":"mix";
    await slot.locator('[data-action="'+selected+'"]').click();
    await click("liveClose");
    await page.locator('#lines .line').nth(1).click();
    await click("liveOpen");
    assert(await el("liveRedo").isChecked(), "Retained proposals must show timed-line permission");
    await click("liveRun");await ready();
    const combined=JSON.parse(await download("liveSave")).lines;
    assert.deepEqual(combined.map(p=>p.row),[0,1]);
    assert.equal(combined[0].choice,selected,"Keep the manual choice on a different row");
    await page.locator('#liveList .liveProposal').nth(1).locator('[data-action="none"]').click();
    await click("liveApply");
    const changed=(await download("lrc")).toString().trim().split("\n");
    const before=original.toString().trim().split("\n");
    assert.notEqual(changed[0],before[0]);assert.deepEqual(changed.slice(1),before.slice(1));
    await click("undo");assert((await download("lrc")).equals(original));
    await page.locator('#lines .line').first().click();
    await click("liveOpen");await el("liveRedo").check();
    await click("liveRun");await ready();
    assert(await el("liveApply").isEnabled());
    await el("liveRedo").uncheck();
    assert(await el("liveApply").isDisabled(),"Opting out must remove previous timed proposals");
    await click("liveClose");assert((await download("lrc")).equals(original));

    // A symbol outside the model alphabet makes both singing passes
    // unavailable. The editor must not silently export a static line.
    await click("source");
    await el("input").fill("[00:01]あ☆い\n[00:03]\n[00:04]<00:04>空<00:05>");
    await click("update");
    const mixed=await download("lrc");
    await click("outputTools");await click("visualAudit");
    assert.match(await read("compareBars"),/static|不会变色|色が変わりません/);
    await click("outputClose");
    await click("liveOpen");
    await el("liveScope").selectOption("all");
    await click("liveRun");await ready();
    const failed=JSON.parse(await download("liveSave"));
    assert.equal(failed.lines.length,1);
    const fallback=failed.lines[0];
    assert.equal(fallback.decision.reason,"unavailable");
    assert.equal(fallback.choice,"estimate");
    assert.equal(fallback.recovery,"estimate");
    assert(fallback.recovery_ms.length>=3);
    await slot.locator('[data-action="none"]').click();
    assert(await el("liveApply").isDisabled());
    await slot.locator('[data-action="estimate"]').click();
    await click("liveApply");
    const restored=(await download("lrc")).toString().trim().split("\n");
    assert.match(restored[0],/<00:0/);
    assert.deepEqual(restored.slice(1),mixed.toString().trim().split("\n").slice(1));
    await click("project");
    const saved=JSON.parse(await download("sessionExport"));
    assert.deepEqual(saved.evidence.estimated,[0]);
    await click("sessionClose");
    await click("undo");assert((await download("lrc")).equals(mixed));
  }
  assert.deepEqual(errors,[]);
  console.log("Live worker, lock, extension, undo, cancellation, voice playback, report and mobile layout passed.");
} finally {await browser.close()}
