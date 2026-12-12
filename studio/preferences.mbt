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
fn show_style() -> Unit {
  text("prefsBaseHex", value("prefsBase").to_upper())
  text("prefsAccentHex", value("prefsAccent").to_upper())
  disable("prefsPlacement", value("prefsGuide") == "off")
  match read_style() {
    Some(settings) => style_sample(settings)
    None => markup("prefsSample", "")
  }
}

///|
fn fill_style(settings : @ass.Style) -> Unit {
  let mode = match settings.guide {
    Off => "off"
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
  show_style()
}

///|
fn read_style() -> @ass.Style? {
  let guide : @ass.Guide = match value("prefsGuide") {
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
  )
}

///|
/// Keep all edits in the dialog until both style and readings are valid.
fn Studio::apply_preferences(self : Studio) -> Unit {
  guard read_style() is Some(settings) else {
    text(
      "prefsError",
      self.locale.pick(
        "字号请输入 36 到 108 之间的整数。", "文字サイズには 36 から 108 までの整数を指定してください。",
        "Use a whole number from 36 to 108 for the font size.",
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
  for id in ["prefsBase", "prefsAccent", "prefsSize"] {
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
