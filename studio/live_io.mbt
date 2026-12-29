///|
extern "js" fn live_inert(disabled : Bool) -> Unit =
  #| disabled => { document.getElementById("liveList").inert=disabled; }

///|
extern "js" fn live_worker(
  wav : Bytes,
  lyrics : String,
  locks : String,
  strength : Int32,
  scan : Bool,
  done : (Bytes, String, String) -> Unit,
  failed : (String) -> Unit,
) -> Unit =
  #| (wav,lyrics,locks,strength,scan,done,failed)=>{
  #|   const panel=document.getElementById("liveDialog");
  #|   try {
  #|     const code=document.getElementById("live-worker").textContent;
  #|     const url=URL.createObjectURL(new Blob([code],{type:"text/javascript"}));
  #|     let worker;
  #|     try {worker=new Worker(url)} finally {URL.revokeObjectURL(url)}
  #|     panel.task=worker;
  #|     const complete=cb=>{
  #|       if(panel.task!==worker)return;
  #|       worker.terminate();panel.task=null;
  #|       if(panel.open)cb();
  #|     };
  #|     worker.onerror=()=>complete(()=>failed("analysis"));
  #|     worker.onmessage=({data})=>complete(()=>data.error?failed(data.error):done(data.wav,data.tails,data.events));
  #|     worker.postMessage({wav,lyrics,locks,strength,scan});
  #|   } catch {panel.task?.terminate();panel.task=null;failed("analysis")}
  #| }

///|
extern "js" fn live_file(
  done : (Bytes, String) -> Unit,
  failed : () -> Unit,
) -> Unit =
  #| (done,failed)=>{
  #|   const panel=document.getElementById("liveDialog");
  #|   const input=document.getElementById("liveVoiceFile");
  #|   input.value="";
  #|   const ticket=panel.ticket={};
  #|   input.onchange=async()=>{
  #|     const file=input.files[0];
  #|     if(!file)return;
  #|     try {
  #|       if(file.size>134217728)throw Error();
  #|       const data=new Uint8Array(await file.arrayBuffer());
  #|       if(panel.open && panel.ticket===ticket)done(data,file.name);
  #|     } catch {if(panel.open&&panel.ticket===ticket)failed()}
  #|   };
  #|   input.click();
  #| }

///|
extern "js" fn live_cleanup() -> Unit =
  #| () => {
  #|   const panel=document.getElementById("liveDialog");
  #|   panel.ticket=null;
  #|   panel.task?.terminate();panel.task=null;
  #|   for(const id of ["liveVoiceFile","liveModelFile"]){
  #|     const el=document.getElementById(id);
  #|     el.value="";el.onchange=null;
  #|   }
  #| }

///|
extern "js" fn live_stop() -> Unit =
  #| () => {
  #|   const d=document.getElementById("liveDialog");
  #|   d.player?.pause();
  #|   if(d.url)URL.revokeObjectURL(d.url);
  #|   d.player=null;d.url=null;
  #|   document.getElementById("liveStop").hidden=true;
  #| }

///|
extern "js" fn live_preview(
  wav : Bytes,
  start : Int32,
  end : Int32,
  stop : () -> Unit,
) -> Unit =
  #| (wav,start,end,stop)=>{
  #|   const d=document.getElementById("liveDialog");
  #|   const a=d.player=new Audio();
  #|   a.src=d.url=URL.createObjectURL(new Blob([wav],{type:"audio/wav"}));
  #|   document.getElementById("liveStop").hidden=false;
  #|   const finish=()=>{if(d.player===a) stop()};
  #|   a.onerror=a.onended=finish;
  #|   a.onloadedmetadata=()=>{
  #|     if(d.player!==a)return;
  #|     a.currentTime=start/1000;
  #|     a.play().then(function watch(){
  #|       if(d.player!==a)return;
  #|       if(a.currentTime*1000>=end)finish();else requestAnimationFrame(watch);
  #|     },finish);
  #|   };
  #| }

///|
extern "js" fn live_action(handler : (String, Int32) -> Unit) -> Unit =
  #| handler=>{
  #|   const list=document.getElementById("liveList");
  #|   list.onclick=e=>{
  #|     const button=e.target.closest("button[data-action]");
  #|     if(button)handler(button.dataset.action,Number(button.dataset.index))
  #|   };
  #|   list.onchange=e=>{
  #|     const box=e.target.closest("input[data-tail]");
  #|     if(box)handler("tail",Number(box.dataset.tail));
  #|   }
  #| }

///|
extern "js" fn live_list(html : String, reset : Bool) -> Unit =
  #| (html,reset)=>{
  #|   const el=document.getElementById("liveList"),scroll=el.scrollTop;
  #|   el.innerHTML=html;
  #|   el.scrollTop=reset?0:scroll;
  #| }

///|
extern "js" fn live_progress(index : Int32, count : Int32) -> Unit =
  #| (index,count)=>{
  #|   const bar=document.getElementById("liveProgress");
  #|   bar.hidden=count===0;
  #|   if(count<0)bar.removeAttribute("value");
  #|   else if(count>0){bar.max=count;bar.value=index}
  #| }
