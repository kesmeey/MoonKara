///|
extern "js" fn preferences_dialog(open : Bool) -> Unit =
  #| open => {
  #|   const panel = document.getElementById("prefs");
  #|   if (open) { panel.showModal(); panel.scrollTop = 0; }
  #|   else panel.close();
  #| }

///|
extern "js" fn insert_dictionary_tab() -> Unit =
  #| () => {
  #|   const field = document.getElementById("prefsDictionary");
  #|   field.setRangeText("\t", field.selectionStart, field.selectionEnd, "end");
  #|   field.focus();
  #| }

///|
extern "js" fn highlight_dictionary_row(row : Int32) -> Unit =
  #| row => {
  #|   const field = document.getElementById("prefsDictionary");
  #|   const rows = field.value.split("\n");
  #|   const start = rows.slice(0, row - 1).reduce((sum, line) => sum + line.length + 1, 0);
  #|   field.focus();
  #|   field.setSelectionRange(start, start + rows[row - 1].length);
  #| }

///|
fn Studio::preference_labels(self : Studio) -> Unit {
  let l = self.locale
  text("preferencesText", l.pick("样式", "書式", "Style"))
  let heading = l.pick(
    "字幕样式与注音", "字幕スタイルと読み方", "Subtitle style and readings",
  )
  title("preferences", heading)
  text("prefsTitle", heading)
  title("prefsClose", l.pick("关闭", "閉じる", "Close"))
  attr(
    "prefsPresets",
    "aria-label",
    l.pick("样式模板", "プリセット", "Style presets"),
  )
  text("presetStarlight", l.pick("星光", "星明かり", "Starlight"))
  text("presetSakura", l.pick("樱花", "桜", "Sakura"))
  text("presetAurora", l.pick("极光", "オーロラ", "Aurora"))
  text(
    "prefsEffectLabel",
    l.pick("逐字效果", "歌詞エフェクト", "Karaoke effect"),
  )
  text("prefsSweep", l.pick("连续扫光", "ワイプ", "Sweep"))
  text("prefsStep", l.pick("逐字跳色", "順に色を変更", "Step"))
  text(
    "prefsFocus",
    l.pick("当前字高亮", "現在の文字のみ", "Current unit"),
  )
  text(
    "prefsPlacementLabel",
    l.pick("注音位置", "読みの位置", "Reading position"),
  )
  text("prefsAbove", l.pick("歌词上方", "歌詞の上", "Above"))
  text("prefsBelow", l.pick("歌词下方", "歌詞の下", "Below"))
  text(
    "prefsGuideLabel",
    l.pick("日语注音", "日本語の読み方", "Japanese reading"),
  )
  text("prefsOff", l.pick("关闭", "なし", "Off"))
  text("leadColor", l.pick("主唱", "主旋律", "Lead"))
  text("harmonyColor", l.pick("和声", "コーラス", "Harmony"))
  text("duetA", l.pick("对唱 A", "デュエット A", "Duet A"))
  text("duetB", l.pick("对唱 B", "デュエット B", "Duet B"))
  text(
    "prefsDual",
    l.pick(
      "振假名 + 罗马音", "振り仮名 + ローマ字", "Furigana + romaji",
    ),
  )
  text("middleLabel", l.pick("渐变中间色", "中間色", "Middle color"))
  text("fontLabel", l.pick("字幕字体", "フォント", "Font family"))
  text(
    "countLabel",
    l.pick("开唱前四拍提示", "カウントイン", "Count-in dots"),
  )
  text(
    "alternateLabel",
    l.pick("双行交替", "2行交互表示", "Alternating lines"),
  )
  text(
    "rimLabel",
    l.pick("外层描边", "二重縁取り", "Outer stroke") + " (0–8)",
  )
  text("prefsRuby", l.pick("逐词振假名", "振り仮名", "Furigana"))
  text(
    "effectsLabel",
    l.pick(
      "描边、阴影与渐变", "縁取り・影・グラデーション", "Outline, shadow and gradient",
    ),
  )
  text("outlineLabel", l.pick("描边", "縁取り", "Outline") + " (0–10)")
  text("shadowLabel", l.pick("阴影", "影", "Shadow") + " (0–8)")
  text(
    "fadeLabel",
    l.pick("淡入淡出", "フェード", "Fade") + " (0–1000 ms)",
  )
  text(
    "gradientLabel",
    l.pick("逐字渐变终色", "最後の文字色", "Gradient end"),
  )
  text("prefsHiragana", l.pick("平假名", "ひらがな", "Hiragana"))
  text("prefsKatakana", l.pick("片假名", "カタカナ", "Katakana"))
  text("prefsRomaji", l.pick("罗马音", "ローマ字", "Romaji"))
  text(
    "prefsSizeLabel",
    l.pick("字号", "文字サイズ", "Font size") + " (36–108)",
  )
  text(
    "prefsAccentLabel",
    l.pick("高亮颜色", "強調色", "Highlight color"),
  )
  text("prefsBaseLabel", l.pick("基础颜色", "基本色", "Base color"))
  text(
    "prefsDictLabel",
    l.pick("自定义读音词典", "ユーザー辞書", "Custom readings"),
  )
  text("prefsTab", l.pick("插入制表符", "タブを挿入", "Insert tab"))
  text(
    "prefsHint",
    l.pick(
      "每行一个词条，原文和假名之间用制表符分隔。自定义读音优先。",
      "1 行に 1 語ずつ、表記と読みをタブで区切ります。登録した読みが優先されます。",
      "Enter one word per line, followed by a tab and its kana reading. Custom readings take priority.",
    ),
  )
  text(
    "prefsReset",
    l.pick("恢复默认样式", "書式をリセット", "Reset style"),
  )
  text("prefsCancel", l.pick("取消", "キャンセル", "Cancel"))
  text("prefsApply", l.pick("应用", "適用", "Apply"))
}

///|
fn effect_name(effect : @ass.Effect) -> String {
  match effect {
    Sweep => "sweep"
    Step => "step"
    Focus => "focus"
  }
}

///|
fn placement_name(placement : @ass.Placement) -> String {
  match placement {
    Above => "above"
    Below => "below"
  }
}

///|
extern "js" fn checked(id : String) -> Bool =
  #| id => document.getElementById(id).checked

///|
extern "js" fn set_checked(id : String, v : Bool) -> Unit =
  #| (id,v) => { document.getElementById(id).checked=v; }

///|
fn show_style() -> Unit {
  disable("middleOn", !checked("gradientOn"))
  disable("prefsMiddle", !checked("gradientOn") || !checked("middleOn"))
  disable("prefsGradient", !checked("gradientOn"))
  text("prefsBaseHex", value("prefsBase").to_upper())
  text("prefsAccentHex", value("prefsAccent").to_upper())
  disable(
    "prefsPlacement",
    value("prefsGuide") == "off" || value("prefsGuide") == "dual",
  )
  match read_style() {
    Some(settings) => style_sample(settings)
    None => markup("prefsSample", "")
  }
}

///|
fn fill_style(settings : @ass.Style) -> Unit {
  let mode = match settings.guide {
    Off => "off"
    Ruby => "ruby"
    Dual => "dual"
    Hiragana => "hiragana"
    Katakana => "katakana"
    Romaji => "romaji"
  }
  set_value("prefsGuide", mode)
  set_value("prefsEffect", effect_name(settings.effect))
  set_value("prefsPlacement", placement_name(settings.placement))
  set_value("prefsAnchor", settings.anchor.to_string())
  set_value("prefsBase", settings.base)
  set_value("prefsAccent", settings.accent)
  set_value("prefsSize", settings.size.to_string())
  set_value("prefsOutline", settings.outline.to_string())
  set_value("prefsShadow", settings.shadow.to_string())
  set_value("prefsRim", settings.rim.to_string())
  set_value("prefsFont", settings.font)
  set_checked("alternateOn", settings.alternate)
  set_checked("countOn", settings.countdown)
  set_checked("middleOn", !settings.middle.is_empty())
  set_value(
    "prefsMiddle",
    if settings.middle.is_empty() {
      "#FF99BA"
    } else {
      settings.middle
    },
  )
  set_value("prefsFade", settings.fade.to_string())
  set_checked("gradientOn", !settings.gradient.is_empty())
  set_value(
    "prefsGradient",
    if settings.gradient.is_empty() {
      "#83DBFF"
    } else {
      settings.gradient
    },
  )
  show_style()
}

///|
fn read_style() -> @ass.Style? {
  let guide : @ass.Guide = match value("prefsGuide") {
    "ruby" => Ruby
    "dual" => Dual
    "hiragana" => Hiragana
    "katakana" => Katakana
    "romaji" => Romaji
    _ => Off
  }
  let effect : @ass.Effect = match value("prefsEffect") {
    "step" => Step
    "focus" => Focus
    _ => Sweep
  }
  let placement : @ass.Placement = if value("prefsPlacement") == "below" {
    Below
  } else {
    Above
  }
  @ass.style(
    value("prefsBase"),
    value("prefsAccent"),
    integer("prefsSize"),
    guide,
    effect~,
    placement~,
    anchor=anchor_value(),
    outline=integer("prefsOutline"),
    shadow=integer("prefsShadow"),
    fade=integer("prefsFade"),
    font=value("prefsFont"),
    rim=integer("prefsRim"),
    alternate=checked("alternateOn"),
    countdown=checked("countOn"),
    middle=if checked("gradientOn") && checked("middleOn") {
      value("prefsMiddle")
    } else {
      ""
    },
    gradient=if checked("gradientOn") { value("prefsGradient") } else { "" },
  )
}

///|
/// Keep all edits in the dialog until both style and readings are valid.
fn Studio::apply_preferences(self : Studio) -> Unit {
  guard read_style() is Some(settings) else {
    text(
      "prefsError",
      self.locale.pick(
        "请检查字号、描边、阴影和淡入淡出，各项须为范围内的整数。",
        "文字サイズ・縁取り・影・フェードを範囲内の整数で指定してください。",
        "Check the font size, outline, shadow and fade. Use whole numbers within the limits.",
      ),
    )
    return
  }
  let tsv = value("prefsDictionary")
  match @reading.dictionary(tsv) {
    Err(line) => {
      text("prefsError", self.locale.bad_dictionary(line))
      highlight_dictionary_row(line)
    }
    Ok(words) => {
      self.settings = settings
      if self.dictionary_text != tsv {
        self.review.invalidate()
      }
      self.dictionary = words
      self.dictionary_text = tsv
      preferences_dialog(false)
      self.redraw()
    }
  }
}

///|
fn Studio::wire_preferences(self : Studio) -> Unit {
  on("preferences", "click", fn() {
    self.pause()
    fill_style(self.settings)
    set_value("prefsDictionary", self.dictionary_text)
    text("prefsError", "")
    preferences_dialog(true)
  })
  for
    id in [
      "prefsBase", "prefsAccent", "prefsSize", "prefsFade", "prefsShadow", "prefsOutline",
      "prefsGradient", "gradientOn", "middleOn", "prefsMiddle", "prefsRim", "prefsFont",
      "alternateOn", "countOn",
    ] {
    on(id, "input", show_style)
  }
  for id in ["prefsGuide", "prefsPlacement", "prefsEffect"] {
    on(id, "change", show_style)
  }
  let preset = fn(p : @ass.Preset) {
    let anchor = value("prefsAnchor")
    fill_style(@ass.preset(p))
    set_value("prefsAnchor", anchor)
  }
  for
    pair in [
      ("leadColor", "#FFDB5C"),
      ("harmonyColor", "#A4F5CA"),
      ("duetA", "#91D5FF"),
      ("duetB", "#FF92BC"),
    ] {
    on(pair.0, "click", fn() {
      set_value("prefsAccent", pair.1)
      show_style()
    })
  }
  on("presetStarlight", "click", fn() { preset(Starlight) })
  on("presetSakura", "click", fn() { preset(Sakura) })
  on("presetAurora", "click", fn() { preset(Aurora) })
  on("prefsTab", "click", insert_dictionary_tab)
  on("prefsReset", "click", fn() {
    fill_style(@ass.defaults())
    text("prefsError", "")
  })
  on("prefsCancel", "click", fn() { preferences_dialog(false) })
  on("prefsClose", "click", fn() { preferences_dialog(false) })
  on("prefsApply", "click", fn() { self.apply_preferences() })
}
