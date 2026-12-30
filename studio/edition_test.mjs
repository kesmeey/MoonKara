import { createRequire } from "node:module";
import { resolve, join } from "node:path";
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
const require = createRequire(new URL("../.tools/browser-test/package.json", import.meta.url));
const { chromium } = require("playwright-core");
const executablePath = process.env.CHROME_BIN || (process.platform === "win32"
  ? join(process.env.ProgramFiles, "Google/Chrome/Application/chrome.exe") : undefined);
const browser = await chromium.launch(executablePath ? {executablePath} : {channel:"chrome"});
const tone=(name,sec=15)=>{
  const n=Math.round(sec*16000);
  const buffer=Buffer.alloc(44+2*n);
  buffer.write("RIFF");buffer.write("WAVEfmt ",8);buffer.write("data",36);
  for(const [off,v] of [[4,buffer.length-8],[16,16],[24,16000],[28,32000],[40,n*2]])buffer.writeUInt32LE(v,off);
  for(const [off,v] of [[20,1],[22,1],[32,2],[34,16]])buffer.writeUInt16LE(v,off);
  for(let i=0;i<n;i++){
    const t=i/16000;
    const gain=(t<2.5)||(t>=3.4&&t<6)||(t>8.3&&t<14.4)?1:0;
    const index=Math.floor(t*5)%3;
    const omega=2*Math.PI*[187.5,250,343.75][index]*t;
    const value=13000*gain*(index===1?.38:.95)*(Math.sin(omega)+.45*Math.sin(2*omega));
    buffer.writeInt16LE(Math.round(value),44+2*i);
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
  await click("source");
  await el("input").fill("[00:00]<00:00>遠くへ <00:03.32>歩こう<00:06>\n[00:06.5]空<00:07>");
  await click("update");
  await page.locator("#lines .line").nth(1).click();
  await click("lineTools");await click("lockRow");
  const original=await download("lrc");
  await load(tone("check.wav"));
  await click("liveOpen");
  assert(await el("editionRun").isDisabled());
  await click("editionLocal");await el("editionDialog").waitFor();
  await click("editionCuts");
  assert.equal(await page.locator("#editionList input").count(),1);
  assert(await el("editionApply").isDisabled());
  await click("editionToggle");
  assert(await el("editionApply").isEnabled(),await read("editionStatus"));
  await click("editionGaps");
  await page.locator("#editionList [data-listen]").first().click();
  await page.waitForFunction(()=>document.querySelector("#liveDialog").player?.currentTime>7);
  await click("editionStop");
  await click("editionClose");await click("editionReview");
  const report=JSON.parse(await download("editionSave"));
  assert.equal(report.splits.length,1);
  assert.deepEqual(report.split_selected,[true]);
  assert(report.gaps.some(g=>g.start_ms>7500&&g.end_ms>12500));
  assert(!JSON.stringify(report).includes("歩こう"));
  await click("editionApply");
  await click("project");
  const session=JSON.parse(await download("sessionExport"));await click("sessionClose");
  assert.deepEqual(session.notes.locked,[2]);
  assert.equal(session.row,2);
  assert.match(session.lyrics,/歩こう<00:06.000>/);
  assert.equal((session.lyrics.match(/遠くへ/g)||[]).length,1);
  await click("undo");assert((await download("lrc")).equals(original));
  await page.setViewportSize({width:360,height:790});
  for(const lang of ["ja","en","zh"]){
    await el("language").selectOption(lang);
    await click("liveOpen");await click("editionLocal");await el("editionDialog").waitFor();
    assert(await el("editionDialog").evaluate(e=>e.scrollWidth<=e.clientWidth+1),lang+" overflow");
    await click("editionClose");await click("liveClose");
  }
  if(process.argv.includes("--model")){
    await page.setViewportSize({width:1366,height:990});
    await click("lineTools");await click("lockRow");
    await choose("import",resolve("examples/ramune/ramune.kara.lrc"));
    await page.waitForFunction(()=>document.querySelectorAll("#lines .line").length===8);
    await load(resolve("examples/ramune/ramune.mp3"));
    const before=await download("lrc");
    const model=resolve("models/nextfire-ja.onnx");
    await click("liveOpen");await el("liveRedo").check();
    await choose("liveModel",model);await ready();
    await click("editionRun");await click("liveCancel");await click("liveClose");
    assert((await download("lrc")).equals(before));
    await click("liveOpen");await el("liveRedo").check();
    await choose("liveModel",model);await ready();await click("editionRun");
    await el("editionDialog").waitFor({timeout:360000});
    const r=JSON.parse(await download("editionSave"));
    assert(r.locations.length>=3,JSON.stringify(r));
    assert(r.locations.every(p=>p.marks_ms.length && p.end_ms>p.marks_ms.at(-1)));
    await page.screenshot({path:resolve("_build/edition-match.png")});
    await click("editionApply");await click("undo");
    assert((await download("lrc")).equals(before));
  }
  assert.deepEqual(errors,[]);
  console.log("Edition gaps, splits, lock mapping, report, preview, undo and mobile checks passed.");
}finally{await browser.close()}
