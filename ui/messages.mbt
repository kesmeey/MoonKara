///|
pub fn Locale::static_line(self : Locale, track : Int32, row : Int32) -> String {
  self.pick(
    "轨道 \{track} 第 \{row} 行缺少逐字打点，字幕不会变色",
    "トラック \{track} の \{row} 行目に単位時刻がないため、色が変わりません",
    "Track \{track}, line \{row} has no word timing and will stay static",
  )
}

///|
/// UI language is independent from the language of the input lyrics.
pub(all) enum Locale {
  Zh
  Ja
  En
}

///|
pub fn Locale::pick(
  self : Locale,
  zh : String,
  ja : String,
  en : String,
) -> String {
  match self {
    Zh => zh
    Ja => ja
    En => en
  }
}

///|
pub fn Locale::help(self : Locale) -> String {
  let about = self.pick(
    "检查逐行或逐字 LRC，导出扫光字幕或校准后的歌词", "LRC・拡張 LRC を確認し、カラオケ字幕や補正済み歌詞を書き出します",
    "Check ordinary or enhanced LRC and export karaoke subtitles or normalized lyrics",
  )
  let note = self.pick(
    "请指定新的输出文件，已有文件不会被覆盖。", "既存のファイルは上書きしません。新しい出力先を指定してください。",
    "Choose a new output path. Existing files are never overwritten.",
  )
  let align = self.pick(
    "align 接受 LRC 或纯文本，根据 16 位 PCM WAV 的音量变化估算时间，保留已有逐字时间。",
    "align は LRC やテキストを読み、16 ビット PCM WAV の音量から時間を推定します。既存の時刻は維持します。",
    "align accepts LRC or plain text and drafts timing from 16-bit PCM WAV levels, preserving existing word times.",
  )
  let extract = self.pick(
    "extract 用 FFmpeg 将第一个音轨转为 44.1 kHz 双声道 16 位 PCM WAV。",
    "extract は FFmpeg で最初の音声トラックを 44.1 kHz ステレオ 16 ビット PCM WAV に変換します。",
    "extract uses FFmpeg to convert the first audio track to a 44.1 kHz stereo 16-bit PCM WAV.",
  )
  let batch = self.pick(
    "batch 将多个 LRC 文件或目录中的歌词导出为 ASS，仅处理当前层。可选择 starlight、sakura、aurora 或导入项目样式。",
    "batch は複数の LRC ファイルや指定フォルダー直下の歌詞を ASS に変換します。starlight、sakura、aurora またはプロジェクトの書式を選べます。",
    "batch exports LRC files or folders (non-recursive) to ASS. Choose starlight, sakura, aurora or a saved project style.",
  )
  let live = self.pick(
    "live 分析当前歌词轨的现场人声，导出事件和尾音建议，最长 30 分钟。混响抑制强度默认为 0，单独运行 dereverb 时默认为 50。输入为 8–96 kHz 的单声道或双声道 16 位 PCM WAV，最大 128 MiB。",
    "live は選択トラックのイベントと語尾候補を出力します（最長 30 分）。残響抑制は既定で無効、dereverb 単独の既定値は 50 です。8～96 kHz のモノラルまたはステレオ 16 ビット PCM WAV（128 MiB 以下）を使用してください。",
    "live reports events and tail suggestions on the active track (30 min max). Suppression defaults to 0 for live and 50 for dereverb. Use 8–96 kHz mono or stereo 16-bit PCM WAV up to 128 MiB.",
  )
  "MoonKara · \{about}\n\n  moonkara [--lang zh|ja|en] check INPUT.lrc\n  moonkara [--lang zh|ja|en] convert INPUT.lrc OUTPUT.ass|OUTPUT.lrc\n  moonkara [--lang zh|ja|en] render PROJECT.moonkara.json OUTPUT.ass|OUTPUT.srt|OUTPUT.vtt\n  moonkara sync ORIGINAL TRACK\n  moonkara [--lang zh|ja|en] live PROJECT.moonkara.json VOICE.wav REPORT.json [--dereverb 0..100]\n  moonkara [--lang zh|ja|en] dereverb VOICE.wav NEW.wav [0..100]\n  moonkara audit PROJECT.moonkara.json [--fonts DIR]\n  moonkara deliver PROJECT.moonkara.json VIDEO_OR_WAV NEW_DIR [--backing FILE] [--harmony FILE] [--fonts DIR] [--alpha] [--clean]\n  moonkara [--lang zh|ja|en] batch [--preset NAME | --style PROJECT.moonkara.json] OUTPUT_DIR INPUT...\n  moonkara [--lang zh|ja|en] extract INPUT_AUDIO_OR_VIDEO OUTPUT.wav\n  moonkara [--lang zh|ja|en] align INPUT.lrc|INPUT.txt AUDIO.wav OUTPUT.ass|OUTPUT.lrc\n  moonkara [--lang zh|ja|en] guide INPUT.lrc OUTPUT.ass hira|kata|romaji|ruby [DICT.tsv]\n  moonkara [--lang zh|ja|en] burn INPUT_VIDEO_OR_WAV SUBTITLES.ass OUTPUT.mp4\n\n\{batch}\n\{extract}\n\{align}\n\{live}\n\{note}\n"
}

///|
pub fn Locale::bad_dictionary(self : Locale, line : Int32) -> String {
  self.pick(
    "词典第 \{line} 行无效或重复，请用制表符分隔原文和假名。",
    "辞書の \{line} 行目が無効または重複しています。表記と読みはタブで区切ってください。",
    "Invalid or duplicate dictionary entry on line \{line}. Separate the word and kana with a tab.",
  )
}

///|
pub fn Locale::reason(self : Locale, code : String) -> String {
  match code {
    "invalid_wav" =>
      self.pick(
        "WAV 文件无效、已损坏或音频为空", "WAV ファイルが無効、破損、または空です",
        "Invalid, damaged or empty WAV file",
      )
    "unsupported_wav" =>
      self.pick(
        "请使用采样率至少为 1 kHz 的单声道或双声道 16 位 PCM WAV",
        "1 kHz 以上のモノラルまたはステレオの 16 ビット PCM WAV を使用してください",
        "Use a mono or stereo 16-bit PCM WAV sampled at 1 kHz or higher",
      )
    "invalid_timestamp" =>
      self.pick(
        "时间标签无效", "タイムタグが無効です", "Invalid timestamp",
      )
    "missing_timestamp" =>
      self.pick(
        "缺少时间标签", "タイムタグがありません", "Missing timestamp",
      )
    "invalid_offset" =>
      self.pick(
        "offset 只能出现一次，须为 ±3600000 内的整数毫秒", "offset は ±3600000 以内の整数（ミリ秒）を一度だけ指定してください",
        "Use a single integer offset within ±3600000 ms",
      )
    "offset_out_of_range" =>
      self.pick(
        "偏移后的时间超出有效范围", "補正後の時刻が範囲外です",
        "Time out of range after offset",
      )
    "invalid_mark" =>
      self.pick(
        "逐字标签须从行首时间或之后开始，按时间递增并包含歌词",
        "単語の時刻は行の開始以降、昇順で歌詞を付けてください",
        "Use increasing word times at or after the line start, with lyrics between tags",
      )
    "ambiguous_marks" =>
      self.pick(
        "逐字歌词每行只能有一个行首时间", "拡張 LRC の行頭時刻は一つだけ指定してください",
        "Enhanced lyrics need one line start per row",
      )
    "unsupported_tag" =>
      self.pick(
        "不支持的标签", "未対応のタグです", "Unsupported tag",
      )
    _ => code
  }
}

///|
pub fn Locale::diagnostic(
  self : Locale,
  error : @moonkara.ImportError,
) -> String {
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

///|
pub fn Locale::plain_error(self : Locale, err : @moonkara.PlainError) -> String {
  let l = self
  match err {
    NoLyrics =>
      l.pick(
        "请先输入歌词。", "歌詞を入力してください。", "Enter lyrics first.",
      )
    TimeTag(n) =>
      l.pick(
        "第 \{n} 行含时间标签，请用逐行 LRC 模式。",
        "\{n} 行目に時刻があります。行単位の LRC を使用してください。",
        "Line \{n} contains tags. Use line-timed LRC.",
      )
    Unreadable(n) =>
      l.pick(
        "第 \{n} 行缺少可用读音。请在“样式”中补充读音，或改用音量估算。",
        "\{n} 行目の読みが不明です。「書式」で読みを追加するか、音量で推定してください。",
        "Missing reading on line \{n}. Add it in Style or draft from levels.",
      )
    Insufficient(0) =>
      l.pick(
        "有效声音不足。请检查音频长度、歌词顺序和演唱段落。",
        "音声が不十分です。音源の長さと歌詞の順序を確認してください。",
        "Insufficient audio. Check the duration and lyric order.",
      )
    Insufficient(n) =>
      l.pick(
        "第 \{n} 行与音频匹配不足。请检查读音和重复段落。原歌词已保留。",
        "\{n} 行目が音声と一致しません。読みと繰り返しを確認してください。変更はありません。",
        "Weak match on line \{n}. Check readings and repeats. Lyrics unchanged.",
      )
    TooLarge =>
      l.pick(
        "歌词或音频过长，请分段对齐。", "歌詞または音源を分割してください。",
        "Split the lyrics and audio into shorter sections.",
      )
    InvalidFrames =>
      l.pick(
        "模型输出不完整，原歌词已保留。", "モデルの出力が不完全です。変更はありません。",
        "Incomplete model output. Lyrics unchanged.",
      )
  }
}
