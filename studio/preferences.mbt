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
    l.pick("扫光颜色", "歌唱後の色", "Sung color"),
  )
  text(
    "prefsBaseLabel",
    l.pick("未唱颜色", "歌唱前の色", "Unsung color"),
  )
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
fn color_labels() -> Unit {
  text("prefsBaseHex", value("prefsBase").to_upper())
  text("prefsAccentHex", value("prefsAccent").to_upper())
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
  set_value("prefsBase", settings.base)
  set_value("prefsAccent", settings.accent)
  set_value("prefsSize", settings.size.to_string())
  color_labels()
}

///|
/// Keep all edits in the dialog until both style and readings are valid.
fn Studio::apply_preferences(self : Studio) -> Unit {
  let guide : @ass.Guide = match value("prefsGuide") {
    "hiragana" => Hiragana
    "katakana" => Katakana
    "romaji" => Romaji
    _ => Off
  }
  guard @ass.style(
      value("prefsBase"),
      value("prefsAccent"),
      integer("prefsSize"),
      guide,
    )
    is Some(settings) else {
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
  on("prefsBase", "input", color_labels)
  on("prefsAccent", "input", color_labels)
  on("prefsTab", "click", insert_dictionary_tab)
  on("prefsReset", "click", fn() {
    fill_style(@ass.defaults())
    text("prefsError", "")
  })
  on("prefsCancel", "click", fn() { preferences_dialog(false) })
  on("prefsClose", "click", fn() { preferences_dialog(false) })
  on("prefsApply", "click", fn() { self.apply_preferences() })
}
