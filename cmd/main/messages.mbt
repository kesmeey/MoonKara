///|
/// UI language is independent from the language of the input lyrics.
enum Locale {
  Zh
  Ja
  En
}

///|
fn Locale::pick(self : Locale, zh : String, ja : String, en : String) -> String {
  match self {
    Zh => zh
    Ja => ja
    En => en
  }
}

///|
fn Locale::help(self : Locale) -> String {
  let about = self.pick(
    "检查逐行 LRC 歌词，导出 ASS 字幕", "行単位の LRC 歌詞を確認し、ASS 字幕に変換します",
    "Check line-timed LRC lyrics and export ASS subtitles",
  )
  let note = self.pick(
    "请指定新的输出文件，已有文件不会被覆盖。", "既存のファイルは上書きしません。新しい出力先を指定してください。",
    "Choose a new output path. Existing files are never overwritten.",
  )
  "MoonKara · \{about}\n\n  moonkara [--lang zh|ja|en] check INPUT.lrc\n  moonkara [--lang zh|ja|en] convert INPUT.lrc OUTPUT.ass\n\n\{note}\n"
}

///|
fn Locale::reason(self : Locale, code : String) -> String {
  match code {
    "invalid_timestamp" =>
      self.pick(
        "时间标签无效", "タイムタグが無効です", "Invalid timestamp",
      )
    "missing_timestamp" =>
      self.pick(
        "缺少时间标签", "タイムタグがありません", "Missing timestamp",
      )
    "unsupported_offset" =>
      self.pick(
        "暂不支持 offset", "offset は未対応です", "Offset tags are unsupported",
      )
    "unsupported_tag" =>
      self.pick(
        "不支持的标签", "未対応のタグです", "Unsupported tag",
      )
    _ => code
  }
}

///|
fn Locale::diagnostic(self : Locale, error : @moonkara.ImportError) -> String {
  match error {
    InvalidLines(issues) => {
      let messages = issues.map(issue => {
        let n = issue.line
        let label = self.pick("第 \{n} 行", "\{n} 行目", "Line \{n}")
        label + " · " + self.reason(issue.message)
      })
      messages.join("\n")
    }
    EmptyLyrics =>
      self.pick(
        "没有带时间的歌词", "時間付きの歌詞がありません", "No timed lyrics found",
      )
    InvalidStart(ms) =>
      self.pick("无效起点", "開始時刻が無効です", "Invalid start") +
      " \{ms} ms"
  }
}
