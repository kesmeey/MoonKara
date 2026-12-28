///|
/// The row order follows the screen, while each number is an ASS Alignment.
fn anchor_name(l : @ui.Locale, n : Int32) -> String {
  match n {
    7 => l.pick("左上", "左上", "Top left")
    8 => l.pick("顶部居中", "上中央", "Top center")
    9 => l.pick("右上", "右上", "Top right")
    4 => l.pick("左侧居中", "左中央", "Middle left")
    5 => l.pick("正中", "中央", "Center")
    6 => l.pick("右侧居中", "右中央", "Middle right")
    1 => l.pick("左下", "左下", "Bottom left")
    3 => l.pick("右下", "右下", "Bottom right")
    _ => l.pick("底部居中", "下中央", "Bottom center")
  }
}

///|
extern "js" fn anchor_value() -> Int32 =
  #| () => Number(document.getElementById("prefsAnchor").value)

///|
fn Studio::display_anchor(self : Studio) -> Unit {
  let n = self.settings.anchor
  let l = self.locale
  let label = l.pick("字幕位置", "字幕の位置", "Position")
  text("anchorLabel", label)
  text("prefsAnchorLabel", label)
  title("anchorToggle", label + " · " + anchor_name(l, n))
  attr("anchorGrid", "aria-label", label)
  let x = 5 + (n - 1) % 3 * 5
  let y = 16 - (n - 1) / 3 * 4
  attr("anchorIcon", "d", "M\{x} \{y}h4")
  attr("picture", "data-anchor", n.to_string())
  for i in 1..<=9 {
    attr("place" + i.to_string(), "aria-pressed", (i == n).to_string())
  }
}

///|
fn Studio::preview_labels(self : Studio) -> Unit {
  self.video_labels()
  let grid = StringBuilder()
  let options = StringBuilder()
  for n in [7, 8, 9, 4, 5, 6, 1, 2, 3] {
    let name = anchor_name(self.locale, n)
    grid.write_string(
      "<button id=\"place\{n}\" data-i=\"\{n}\" title=\"\{name}\" aria-label=\"\{name}\"></button>",
    )
    options.write_string("<option value=\"\{n}\">\{name}</option>")
  }
  markup("anchorGrid", grid.to_string())
  let previous = value("prefsAnchor")
  markup("prefsAnchor", options.to_string())
  if !previous.is_empty() {
    set_value("prefsAnchor", previous)
  }
  self.display_anchor()
}

///|
/// Hover and focus are temporary. Commit the position only on activation.
extern "js" fn anchor_events(cancel : () -> Unit) -> Unit =
  #| cancel => {
  #|   const grid = document.getElementById("anchorGrid");
  #|   const toggle = document.getElementById("anchorToggle");
  #|   const preview = e => {
  #|     if (e.target.dataset.i) grid.parentElement.dataset.anchor = e.target.dataset.i;
  #|   };
  #|   grid.addEventListener("pointerover", preview);
  #|   grid.addEventListener("focusin", preview);
  #|   const outside = e => {
  #|     if (!grid.hidden && !grid.contains(e.target) && !toggle.contains(e.target)) cancel();
  #|   };
  #|   document.addEventListener("pointerdown",outside);
  #|   document.addEventListener("focusin",outside);
  #|   document.addEventListener("keydown",e => {
  #|     if (grid.hidden || e.key !== "Escape") return;
  #|     cancel();
  #|     toggle.focus({preventScroll:true});
  #|   });
  #| }

///|
extern "js" fn anchors_open() -> Bool =
  #| () => !document.getElementById("anchorGrid").hidden

///|
extern "js" fn anchor_focus(id : String) -> Unit =
  #| id => document.getElementById(id).focus({preventScroll:true})

///|
fn Studio::close_anchors(self : Studio) -> Unit {
  if anchors_open() {
    hide("anchorGrid", true)
    attr("anchorToggle", "aria-expanded", "false")
    self.display_anchor()
  }
}

///|
fn Studio::wire_preview(self : Studio) -> Unit {
  self.wire_video()
  anchor_events(fn() { self.close_anchors() })
  on("anchorToggle", "click", fn() {
    if anchors_open() {
      self.close_anchors()
    } else {
      self.pause()
      // A pause between phrases should still show where the next text goes.
      attr("captions", "data-sample", self.view.song.cues[self.view.row].text)
      hide("anchorGrid", false)
      attr("anchorToggle", "aria-expanded", "true")
      anchor_focus("place" + self.settings.anchor.to_string())
    }
  })
  on_index("anchorGrid", fn(n) {
    let s = self.settings
    guard @ass.style(
        s.base,
        s.accent,
        s.size,
        s.guide,
        effect=s.effect,
        placement=s.placement,
        anchor=n,
        outline=s.outline,
        shadow=s.shadow,
        fade=s.fade,
        gradient=s.gradient,
        middle=s.middle,
        rim=s.rim,
        countdown=s.countdown,
        alternate=s.alternate,
        font=s.font,
      )
      is Some(settings) else {
      return
    }
    self.settings = settings
    self.close_anchors()
    anchor_focus("anchorToggle")
    self.autosave()
  })
}
