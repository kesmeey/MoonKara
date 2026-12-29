///|
priv struct Ink {
  pixels : Bytes
  left : Int32
  right : Int32
  top : Int32
  bottom : Int32
  bands : Int32
}

///|
fn coverage(mask : Bytes) -> Ink {
  let mut left = 1920
  let mut right = -1
  let mut top = 1080
  let mut bottom = -1
  let mut bands = 0
  for y in 0..<1080 {
    let mut row = false
    for x in 0..<1920 {
      if mask[y * 1920 + x] > 24 {
        row = true
        left = left.min(x)
        right = right.max(x)
      }
    }
    if row {
      if top == 1080 || y - bottom > 3 {
        bands += 1
      }
      top = top.min(y)
      bottom = y
    }
  }
  { pixels: mask, left, right, top, bottom, bands, }
}

///|
fn touches(a : Ink, b : Ink) -> Bool {
  let x1 = a.left.max(b.left)
  let x2 = a.right.min(b.right)
  let y1 = a.top.max(b.top)
  let y2 = a.bottom.min(b.bottom)
  if x1 > x2 || y1 > y2 {
    return false
  }
  let mut count = 0
  for y in y1..<=y2 {
    for x in x1..<=x2 {
      let pos = y * 1920 + x
      if a.pixels[pos] > 64 && b.pixels[pos] > 64 {
        count += 1
        if count > 20 {
          return true
        }
      }
    }
  }
  false
}

///|
fn font_key(name : String) -> String {
  name
  .to_lower()
  .replace_all(old=" ", new="")
  .replace_all(old="-", new="")
  .replace_all(old="_", new="")
}

///|
async fn raster(
  stage : String,
  file : String,
  ms : Int32,
  fonts : String,
  issues : Map[String, Bool],
) -> Ink {
  let filter = "settb=1/1000,setpts=PTS+\{ms},ass=\{file}:alpha=1\{fonts},alphaextract"
  let result = ff(stage, [
    "-nostdin", "-hide_banner", "-v", "info", "-f", "lavfi", "-i", "color=black@0:s=1920x1080:r=1:d=1,format=rgba",
    "-vf", filter, "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "gray", "pipe:1",
  ])
  for line in result.stderr_text().split("\n") {
    if line.split_once("fontselect: (") is Some((_, tail)) &&
      tail.split_once(") -> ") is Some((spec, name)) &&
      spec.split_once(",") is Some((wanted, _)) &&
      !font_key(name.to_owned()).contains(font_key(wanted.to_owned())) {
      issues[wanted.to_owned() + " → " + name.trim().to_owned()] = true
    }
    if line.contains("failed to find") ||
      line.contains("Failed to find") ||
      line.contains("Glyph 0x") {
      if !line.contains("selecting one more") {
        issues[line.trim().to_owned()] = true
      }
    }
  }
  let mask = result.stdout_binary()
  guard mask.length() == 1920 * 1080 else { fail("Incomplete alpha frame") }
  coverage(mask)
}

///|
fn audit_times(pack : Package) -> Array[Int32] {
  let candidates = []
  for t in pack.tracks {
    for c in t.cues {
      candidates.push(
        (c.start_ms + (c.end_ms - c.start_ms) / 2, c.text.char_length()),
      )
    }
  }
  candidates.sort_by((a, b) => a.0.compare(b.0))
  let picked : Map[Int32, Bool] = Map([])
  let count = candidates.length()
  if count <= 24 {
    for pair in candidates {
      picked[pair.0] = true
    }
  } else {
    for i in 0..<16 {
      picked[candidates[(count - 1) * i / 15].0] = true
    }
    candidates.sort_by((a, b) => b.1.compare(a.1))
    for pair in candidates {
      if picked.length() >= 24 {
        break
      }
      picked[pair.0] = true
    }
  }
  let times = picked.keys().to_array()
  times.sort()
  times
}

///|
/// Sample the exact ASS stream including the guide text, not the browser
/// estimate. Isolate active tracks only when a collision is possible.
async fn inspect_pixels(
  pack : Package,
  stage : String,
  fonts : String,
  l : @ui.Locale,
) -> String {
  let times = audit_times(pack)
  let messages = StringBuilder()
  let issues : Map[String, Bool] = Map([])
  let mut warnings = 0
  let mark = fn(ms : Int32, msg : String) {
    warnings += 1
    messages.write_string("\n⚠ \{ms} ms · \{msg}")
  }
  // Inspect every line: sampling frames for layout cannot detect a
  // missing sweep. Fully static tracks (e.g. translations) are intentional.
  for i, track in pack.tracks {
    if track.cues.any(c => !c.marks.is_empty()) {
      for j, cue in track.cues {
        if cue.marks.is_empty() {
          mark(cue.start_ms, l.static_line(i + 1, j + 1))
        }
      }
    }
  }
  let separate = pack.tracks.length() > 1
  if separate {
    for i, t in pack.tracks {
      @fs.write_text(
        "\{stage}/track\{i}.ass",
        @ass.render_tracks([t], notes=[pack.notes[i]]),
      )
    }
  }
  for ms in times {
    let ink = raster(stage, "caption.ass", ms, fonts, issues)
    if ink.right < 0 {
      mark(
        ms,
        l.pick(
          "无可见文字", "文字が表示されません", "No visible glyphs",
        ),
      )
      continue
    }
    if ink.left < 96 || ink.right >= 1824 || ink.top < 54 || ink.bottom >= 1026 {
      mark(
        ms,
        l.pick("超出 5% 安全区", "安全領域外", "Outside 5% safe area") +
        " [\{ink.left},\{ink.top}–\{ink.right},\{ink.bottom}]",
      )
    }
    let others : Array[Ink] = []
    for i, t in pack.tracks {
      let active = t.cues.filter(c => c.start_ms <= ms && ms < c.end_ms)
      if active.is_empty() {
        continue
      }
      let part = if separate {
        raster(stage, "track\{i}.ass", ms, fonts, issues)
      } else {
        ink
      }
      if others.any(a => touches(a, part)) {
        mark(
          ms,
          l.pick(
            "轨道单独渲染时重叠，请检查播放器排版", "トラックの配置を確認",
            "Isolated tracks overlap. Check player stacking",
          ),
        )
      }
      if separate {
        others.push(part)
      }
      let s = t.settings
      if active.length() == 1 &&
        s.guide is (Dual | Ruby) &&
        part.bands < 2 &&
        active[0].text.iter().any(c => c is ('一'..<='龯')) {
        mark(
          ms,
          l.pick(
            "注音与正文未分开或缺少读音", "読みと本文の間隔・読み方を確認",
            "Check missing or merged readings",
          ),
        )
      }
      if s.alternate && active.length() > 1 {
        mark(
          ms,
          l.pick(
            "交替行时间交叠", "行の時刻が重複", "Overlapping alternating lines",
          ),
        )
      }
    }
  }
  if separate {
    for i in 0..<pack.tracks.length() {
      @fs.remove("\{stage}/track\{i}.ass")
    }
  }
  for detail in issues.keys() {
    warnings += 1
    messages.write_string(
      "\n⚠ " +
      l.pick(
        "字体替代或缺字", "代替フォント・欠字", "Font substitution or missing glyph",
      ) +
      " · " +
      detail,
    )
  }
  let n = times.length()
  l.pick(
    "字幕抽检 \{n} 帧 · \{warnings} 条提示",
    "字幕検査 \{n} フレーム · 注意 \{warnings} 件",
    "Subtitle check · \{n} frames · \{warnings} warnings",
  ) +
  " · 1920×1080" +
  messages.to_string()
}
