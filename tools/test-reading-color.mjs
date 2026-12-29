// Offline libass integration test. Compare the actual colour of glyphs on
// the top/bottom bands against the independent timestamps in the project.
import assert from "node:assert/strict";
import {mkdtempSync,writeFileSync,readFileSync} from "node:fs";
import {spawnSync} from "node:child_process";
import {join,resolve} from "node:path";
import {fileURLToPath} from "node:url";
process.chdir(fileURLToPath(new URL("../",import.meta.url)));
const dir=mkdtempSync(resolve("_build/reading-"));
const ff=process.env.MOONKARA_FFMPEG||"ffmpeg";
const cli=resolve(process.argv[2]||"dist/MoonKara.exe");
const project=JSON.parse(readFileSync("examples/ramune/ramune.moonkara.json","utf8"));
Object.assign(project,{
  row:0,unit:0,ms:0,lyrics:"[00:00.000]<00:00.500>海<00:01.500>星<00:02.500>\n",
  readings:"海\tうみ\n星\tほし"
});
Object.assign(project.style,{
  base:"#FFFFFF",accent:"#FF4400",gradient:"#00AAFF",size:96,anchor:5,
  fade:0,outline:2,rim:0,shadow:0,alternate:false,countdown:false
});
function run(path,args){
  const p=spawnSync(path,args,{cwd:dir,windowsHide:true,timeout:60000,maxBuffer:32*1024*1024});
  if(p.error) throw p.error;
  assert.equal(p.status,0,p.stderr.toString());return p.stdout;
}
const width=400,height=320;
function frame(buf,index){
  const offset=width*height*3*index;
  const bands=[];
  for(let y=0;y<height;y++){
    const row=[0,0,0];
    for(let x=0;x<width;x++){
      const i=offset+(width*y+x)*3;
      const r=buf[i],g=buf[i+1],b=buf[i+2];
      if(r>135 && r>b+95)row[0]++;
      else if(b>135 && b>r+95)row[1]++;
      else if(Math.min(r,g,b)>135)row[2]++;
    }
    if(row[0]+row[1]+row[2]<2)continue;
    if(!bands.length || y>bands.at(-1).y+5)bands.push({y,ink:[0,0,0]});
    const band=bands.at(-1);band.y=y;
    row.forEach((v,i)=>band.ink[i]+=v);
  }
  return bands.map(b=>b.ink);
}
for(const [guide,effect,placement] of [
  ["ruby","sweep","above"],["ruby","sweep","below"],["ruby","step","above"],
  ["ruby","focus","below"],["hiragana","sweep","above"],["katakana","step","below"],
  ["dual","sweep","above"]
]){
  Object.assign(project.style,{guide,effect,placement});
  const name=[guide,effect,placement].join("-");
  writeFileSync(join(dir,name+".json"),JSON.stringify(project));
  run(cli,["render",name+".json",name+".ass"]);
  const buf=run(ff,["-v","error","-nostdin","-f","lavfi","-i","color=c=black:s=1920x1080:d=2.5:r=4",
    "-vf","format=rgb24,ass="+name+".ass,crop="+width+":"+height+":760:380","-pix_fmt","rgb24","-f","rawvideo","-"]);
  const frames=[1,4,7,9].map(i=>frame(buf,i));
  for (const bands of frames)assert.equal(bands.length,guide==="dual"?3:2,JSON.stringify({name,bands}));
  // In dual mode only romaji is outside the synchronized pair.
  for(let k=0;k<2;k++){
    const [before,mid,late,last]=frames.map(f=>f[k]);
    const context=JSON.stringify({name,k,before,mid,late,last});
    assert(before[0]+before[1]<5 && before[2]>30,context);
    assert(mid[0]>10 && mid[1]<5 && mid[2]>10,context);
    assert(late[1]>10 && last[1]>10,context);
    if(effect==="focus")assert(late[0]<5 && late[2]>10,context);
    else assert(last[0]>10,context);
    if(effect==="sweep")assert(last[0]>mid[0] && last[1]>late[1],context);
  }
  console.log(name,"passed");
}
