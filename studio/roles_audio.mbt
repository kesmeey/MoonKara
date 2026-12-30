///|
extern "js" fn part_open_audio(
  done : (String, Bytes) -> Unit,
  fail : () -> Unit,
) -> Unit =
  #| (done,fail) => {
  #|   const box=document.getElementById("trackPanel"), input=document.getElementById("partFile");
  #|   const ticket=box.partTicket={};
  #|   input.value="";
  #|   input.onchange=async()=>{
  #|     const f=input.files[0];
  #|     if(!f)return;
  #|     try {
  #|       if(f.size>134217728)throw Error();
  #|       const bytes=new Uint8Array(await f.arrayBuffer());
  #|       if(box.open&&box.partTicket===ticket)done(f.name,bytes);
  #|     } catch {if(box.open&&box.partTicket===ticket)fail()}
  #|   };
  #|   input.click();
  #| }

///|
extern "js" fn part_reset() -> Unit =
  #| () => {
  #|   const box=document.getElementById("trackPanel"), input=document.getElementById("partFile");
  #|   box.partTicket=null;
  #|   input.value="";input.onchange=null;
  #|   box.partSound?.pause();
  #|   if(box.partURL)URL.revokeObjectURL(box.partURL);
  #|   box.partSound=null;box.partURL=null;
  #| }

///|
extern "js" fn part_playing() -> Bool =
  #| () => !!document.getElementById("trackPanel").partSound

///|
extern "js" fn part_play(
  data : Bytes,
  at : Int32,
  end : Int32,
  done : () -> Unit,
) -> Unit =
  #| (data,at,end,done)=>{
  #|   const box=document.getElementById("trackPanel");
  #|   const a=box.partSound=new Audio();
  #|   const stop=()=>{if(box.partSound===a)done()};
  #|   a.onerror=a.onended=stop;
  #|   a.onloadedmetadata=()=>{
  #|     if(box.partSound!==a)return;
  #|     a.currentTime=at/1000;
  #|     a.play().then(function watch(){
  #|       if(box.partSound!==a)return;
  #|       if(a.currentTime*1000>=end)stop();else requestAnimationFrame(watch);
  #|     },stop)
  #|   };
  #|   a.src=box.partURL=URL.createObjectURL(new Blob([data],{type:"audio/wav"}));
  #| }

///|
fn Studio::part_source(self : Studio) -> Unit {
  let l = self.locale
  let active = self.mixer.active + 1
  let bound = self.mixer.current().part_audio is Some(_)
  let missing = self.wav is None
  let name = if missing {
    l.pick(
      "请先载入原始录音或视频", "原音または動画を開いてください",
      "First load the original audio or video",
    )
  } else if bound {
    self.part_name()
  } else {
    l.pick("共用原音", "共通音源", "Shared mix") +
    " · " +
    self.wav_name
  }
  text(
    "partSource",
    l.pick("当前轨 \{active}", "トラック \{active}", "Track \{active}") +
    " · " +
    name,
  )
  text(
    "partListen",
    if part_playing() {
      l.pick("停止", "停止", "Stop")
    } else {
      l.pick("试听当前行", "選択行を試聴", "Listen to line")
    },
  )
  disable("partBind", missing)
  disable("partListen", missing)
  disable("partAlign", missing)
  hide("partClear", !bound)
}

///|
fn Studio::part_refresh(self : Studio) -> Unit {
  part_reset()
  text("partMediaStatus", "")
  self.part_source()
  self.part_rows()
}

///|
fn Studio::part_bind(self : Studio) -> Unit {
  guard self.wav is Some(mix) else { return }
  part_reset()
  self.part_source()
  let epoch = self.mixer.epoch
  let l = self.locale
  let fail = fn() {
    if self.mixer.epoch == epoch {
      text(
        "partMediaStatus",
        l.pick(
          "请选择不超过 128 MiB 的 16 位 PCM WAV，时长须与原音相差不超过 150 ms。",
          "128 MiB 以内の 16 bit PCM WAV を指定してください。原音との長さの差は 150 ms 以内です。",
          "Choose a 16-bit PCM WAV up to 128 MiB, within 150 ms of the mix duration.",
        ),
      )
    }
  }
  part_open_audio(
    fn(name, data) {
      guard self.mixer.epoch == epoch else { return }
      guard @audio.decode_wav(data) is Ok(envelope) &&
        (envelope.duration_ms - mix.duration_ms).abs() <= 150 else {
        fail()
        return
      }
      self.mixer.current().part_audio = Some({ name, data, envelope, })
      self.part_source()
      text(
        "partMediaStatus",
        l.pick(
          "已绑定，请试听确认起点。", "設定しました。冒頭の同期を確認してください。",
          "Assigned. Listen to check the start time.",
        ),
      )
    },
    fail,
  )
}

///|
fn Studio::wire_parts(self : Studio) -> Unit {
  on("partMode", "change", fn() { self.part_rows() })
  on("partRows", "change", fn() { self.part_controls() })
  on("partLrc", "input", fn() { self.part_controls() })
  on("partAuto", "click", fn() {
    set_value("partMode", "inline")
    self.part_rows(detect=true)
  })
  on("partCreate", "click", fn() { self.part_create() })
  on("partBind", "click", fn() { self.part_bind() })
  on("partClear", "click", fn() {
    part_reset()
    self.mixer.current().part_audio = None
    text("partMediaStatus", "")
    self.part_source()
  })
  on("partListen", "click", fn() {
    let halt = part_playing()
    part_reset()
    if !halt && self.part_wav() is Some(data) {
      let c = self.view.song.cues[self.view.row]
      part_play(
        data,
        (c.start_ms - 180).max(0),
        c.end_ms.min(self.duration) + 200,
        fn() {
          part_reset()
          self.part_source()
        },
      )
    }
    self.part_source()
  })
  on("partAlign", "click", fn() {
    part_reset()
    tool_panel("trackPanel", false)
    let pending = self.view.song.cues.any(c => c.marks.is_empty()) ||
      !self.review.estimated.is_empty()
    self.open_alignment(if pending { TimedLines } else { Selection })
  })
  on("trackPanel", "close", fn() {
    part_reset()
    part_more(false)
  })
  let clear = fn() {
    part_reset()
    for slot in self.mixer.slots {
      slot.part_audio = None
    }
  }
  on("wav", "media-ready", clear)
  on("detach", "click", clear)
}
