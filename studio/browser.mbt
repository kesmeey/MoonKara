///|
/// DOM bindings for the offline page. Keep project state and timing in MoonBit.
extern "js" fn text(id : String, value : String) -> Unit =
  #| (id, value) => { document.getElementById(id).textContent = value; }

///|
extern "js" fn markup(id : String, value : String) -> Unit =
  #| (id, value) => { document.getElementById(id).innerHTML = value; }

///|
extern "js" fn attr(id : String, name : String, value : String) -> Unit =
  #| (id, name, value) => { document.getElementById(id).setAttribute(name, value); }

///|
extern "js" fn value(id : String) -> String =
  #| id => document.getElementById(id).value

///|
extern "js" fn set_value(id : String, data : String) -> Unit =
  #| (id, data) => { document.getElementById(id).value = data; }

///|
extern "js" fn integer(id : String) -> Int32 =
  #| id => {
  #|   const n = document.getElementById(id).valueAsNumber;
  #|   return Number.isInteger(n) && Math.abs(n) <= 2147483647 ? n : -2147483648;
  #| }

///|
extern "js" fn disable(id : String, disabled : Bool) -> Unit =
  #| (id, disabled) => { document.getElementById(id).disabled = disabled; }

///|
extern "js" fn hide(id : String, hidden : Bool) -> Unit =
  #| (id, hidden) => { document.getElementById(id).hidden = hidden; }

///|
extern "js" fn on(id : String, event : String, handler : () -> Unit) -> Unit =
  #| (id, event, handler) => { document.getElementById(id).addEventListener(event, () => handler()); }

///|
extern "js" fn on_index(id : String, handler : (Int32) -> Unit) -> Unit =
  #| (id, handler) => {
  #|   document.getElementById(id).onclick = e => {
  #|     const item = e.target.closest("button[data-i]");
  #|     if (item) handler(Number(item.dataset.i));
  #|   };
  #| }

///|
extern "js" fn select_item(id : String, index : Int32) -> Unit =
  #| (id, index) => {
  #|   const list = document.getElementById(id);
  #|   const old = list.querySelector(".selected"), item = list.children[index];
  #|   if (old === item) return;
  #|   old?.classList.remove("selected");
  #|   old?.removeAttribute("aria-current");
  #|   if (!item) return;
  #|   item.classList.add("selected");
  #|   item.setAttribute("aria-current","true");
  #|   const a = list.getBoundingClientRect(), b = item.getBoundingClientRect();
  #|   if (b.bottom > a.bottom || b.top < a.top) list.scrollTop += b.top - a.top - a.height/2 + b.height/2;
  #|   if (b.right > a.right || b.left < a.left) list.scrollLeft += b.left - a.left - a.width/2 + b.width/2;
  #| }

///|
extern "js" fn notify(msg : String) -> Unit =
  #| msg => {
  #|   const box = document.getElementById("notice");
  #|   box.textContent = msg;
  #|   box.hidden = false;
  #|   clearTimeout(box.timer);
  #|   box.timer = setTimeout(() => box.hidden = true, 5300);
  #| }

///|
extern "js" fn example() -> String =
  #| () => document.getElementById("example").textContent

///|
extern "js" fn dialog(open : Bool) -> Unit =
  #| open => { const el = document.getElementById("raw"); open ? el.showModal() : el.close(); }

///|
extern "js" fn pick_file(
  id : String,
  loaded : (String, Bytes) -> Unit,
  failed : () -> Unit,
) -> Unit =
  #| (id, loaded, failed) => {
  #|   const input = document.getElementById(id);
  #|   input.value = "";
  #|   input.onchange = async () => {
  #|     const f = input.files[0];
  #|     if (!f) return;
  #|     let data;
  #|     try { data = new Uint8Array(await f.arrayBuffer()); } catch { failed(); return; }
  #|     loaded(f.name, data);
  #|   };
  #|   input.click();
  #| }

///|
extern "js" fn save(name : String, data : String) -> Unit =
  #| (name, data) => {
  #|   const link = document.createElement("a");
  #|   link.href = URL.createObjectURL(new Blob([data], {type:"text/plain;charset=utf-8"}));
  #|   link.download = name;
  #|   link.click();
  #|   setTimeout(() => URL.revokeObjectURL(link.href), 3000);
  #| }

///|
extern "js" fn attach(data : Bytes) -> Unit =
  #| data => {
  #|   const audio = document.getElementById("media");
  #|   if (audio.src) URL.revokeObjectURL(audio.src);
  #|   audio.src = URL.createObjectURL(new Blob([data], {type:"audio/wav"}));
  #| }

///|
extern "js" fn media_play(ms : Int32, fail : () -> Unit) -> Unit =
  #| (ms, fail) => {
  #|   const audio = document.getElementById("media");
  #|   audio.currentTime = ms / 1000;
  #|   audio.play().catch(error => { if (error.name !== "AbortError") fail(); });
  #| }

///|
extern "js" fn media_stop() -> Unit =
  #| () => { document.getElementById("media").pause(); }

///|
extern "js" fn detach() -> Unit =
  #| () => {
  #|   const audio = document.getElementById("media");
  #|   URL.revokeObjectURL(audio.src);
  #|   audio.removeAttribute("src");
  #|   audio.load();
  #|   document.getElementById("wave").width = 0;
  #| }

///|
extern "js" fn highlight(i : Int32) -> Unit =
  #| i => {
  #|   const list = document.getElementById("units");
  #|   const old = list.querySelector(".sounding"), next = list.children[i];
  #|   if (old === next) return;
  #|   old?.classList.remove("sounding");
  #|   next?.classList.add("sounding");
  #| }

///|
extern "js" fn media_time() -> Int32 =
  #| () => Math.round(document.getElementById("media").currentTime * 1000)

///|
extern "js" fn now() -> Double =
  #| () => performance.now()

///|
extern "js" fn frame(callback : () -> Unit) -> Unit =
  #| callback => { requestAnimationFrame(() => callback()); }

///|
extern "js" fn progress(ms : Int32, duration : Int32) -> Unit =
  #| (ms, duration) => {
  #|   const slider = document.getElementById("seek");
  #|   slider.max = duration;
  #|   slider.value = ms;
  #|   slider.style.setProperty("--pct", (ms * 100 / duration) + "%");
  #| }

///|
extern "js" fn waveform(heights : FixedArray[Double]) -> Unit =
  #| heights => {
  #|   const canvas = document.getElementById("wave");
  #|   canvas.width = heights.length * 4;
  #|   canvas.height = 80;
  #|   const ctx = canvas.getContext("2d");
  #|   ctx.fillStyle = "#b9a4f6";
  #|   heights.forEach((h,i) => ctx.fillRect(i * 4, 40 - h * 40, 2.5, h * 80));
  #| }

///|
extern "js" fn set_language(code : String) -> Unit =
  #| code => { document.documentElement.lang = code; }
