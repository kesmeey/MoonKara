// Optional native integration test. Requires a local build and FFmpeg with libass.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdtempSync, readFileSync,writeFileSync,existsSync,readdirSync} from "node:fs";
import {join,resolve} from "node:path";
import {fileURLToPath} from "node:url";
process.chdir(fileURLToPath(new URL("../",import.meta.url)));
const dir=mkdtempSync(resolve("_build/delivery-"));
const exe=resolve(process.argv[2] || "dist/MoonKara.exe");
const ffmpeg=process.env.MOONKARA_FFMPEG||"ffmpeg";
const project="examples/ramune/ramune-stage.moonkara.json";
const mp3="examples/ramune/ramune.mp3";
const dest=join(dir,"納品 01"), media=join(dir,"映像 01.mp4");
function run(program,args,ok=true){
  const p=spawnSync(program,args,{windowsHide:true,timeout:120000,maxBuffer:8<<20});
  if(p.error)throw p.error;
  if(ok)assert.equal(p.status,0,p.stderr.toString());
  else assert.notEqual(p.status,0);
  return p.stdout;
}
const ff=(...args)=>run(ffmpeg,["-v","error","-nostdin","-n",...args]);
const cli=(...args)=>run(exe,args).toString();
ff("-f","lavfi","-i","color=0x213251:s=640x360:r=24:d=10","-i",mp3,"-t","10","-c:v","libx264","-c:a","aac",media);
const track=join(dir,"伴奏.wav"),harmony=join(dir,"和声.wav");
// Use transformed copies of the project demo as fixtures, never real user tracks.
ff("-i",mp3,"-t","10","-af","volume=0.25",track);
ff("-i",mp3,"-t","10","-af","adelay=300:all=1,volume=0.18",harmony);
const result=JSON.parse(cli("sync",mp3,harmony).trim().split("\n").at(-1));
assert.equal(result.kind,"fixed");assert.equal(result.lag_ms,300);
assert(result.probes.filter(p=>p.source==="waveform" && p.lag_ms===300).length>=4);
const test=JSON.parse(readFileSync(project,"utf8"));
test.style.font="MoonKara Missing 7865";
const missing=join(dir,"missing.json");
writeFileSync(missing,JSON.stringify(test));
const report=cli("--lang","en","audit",missing);
assert.match(report,/substitution|missing glyph/i);
assert.doesNotMatch(report,/will stay static/);
test.lyrics="[00:00.000]<00:00.000>星<00:01.000>\n[00:01.000]夜空\n[00:02.000]\n";
test.notes={pins:[],locked:[]};
test.evidence={weak:[],estimated:[]};
test.row=0;test.unit=0;test.ms=0;
const mixed=join(dir,"mixed.json");
writeFileSync(mixed,JSON.stringify(test));
assert.match(cli("--lang","en","audit",mixed),/1000 ms .*Track 1, line 2 .*will stay static/);
const deliver=["deliver",project,media,dest,"--backing",track,"--harmony",harmony,"--alpha","--clean"];
cli(...deliver);
const files=["on-vocal.mp4","off-vocal.mp4","with-harmony.mp4"];
const hash=(file,selector)=>ff("-i",join(dest,file),"-map",selector,"-c","copy","-f","hash","-").toString();
assert.equal(new Set(files.map(f=>hash(f,"0:v"))).size,1);
assert.equal(new Set(files.map(f=>hash(f,"0:a"))).size,3);
for(const file of [...files,"clean.mp4","overlay.mov"]){
  ff("-xerror","-i",join(dest,file),"-f","null","-");
}
function alpha(t) {
  return ff("-ss",String(t),"-i",join(dest,"overlay.mov"),"-vf","alphaextract","-frames:v","1","-pix_fmt","gray","-f","rawvideo","-");
}
assert.equal(alpha(.5).length,640*360);
assert(!alpha(.5).some(x=>x));
assert(alpha(6.6).some(x=>x===255));
for(const ext of ["vtt","srt","ass"]){
  const expected=join(dir,"compare."+ext);
  cli("render",project,expected);
  assert.deepEqual(readFileSync(join(dest,"caption."+ext)),readFileSync(expected));
}
const original=readFileSync(join(dest,"report.txt"));
const check=JSON.parse(original.toString().trim().split("\n").at(-1));
assert.equal(check.kind,"fixed");
assert.equal(check.lag_ms,0);
assert(check.probes.some(p=>p.source==="waveform"));
run(exe,deliver,false);
assert.deepEqual(readFileSync(join(dest,"report.txt")),original);
const bad=join(dir,"bad.wav"),failed=join(dir,"failed");
writeFileSync(bad,"Not audio");
run(exe,["deliver",project,bad,failed],false);
assert(!existsSync(failed));
assert(!readdirSync(dir).some(p=>p.startsWith(".moonkara-")));
console.log("Sync, font warning, 3 audio variants, shared video, clean and alpha, SRT, WebVTT, ASS, error cleanup passed.",dir);
