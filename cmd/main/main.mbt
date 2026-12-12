///|
async fn stop(message : String, code : Int32) -> Unit {
  @stdio.stderr.text.write(message + "\n")
  @env.exit(code)
}

///|
fn draft_report(
  locale : @ui.Locale,
  estimated : Int32,
  kept : Int32,
  skipped : Int32,
) -> String {
  locale.pick(
    "已估算 \{estimated} 行，保留已有逐字时间 \{kept} 行，跳过 \{skipped} 行。\n草稿依据音量变化生成，请试听校对。\n",
    "推定 \{estimated} 行、既存のタイミングを維持 \{kept} 行、スキップ \{skipped} 行。\n音量の変化から推定した下書きです。再生して確認してください。\n",
    "Estimated \{estimated} lines · kept \{kept} · skipped \{skipped}\nThis draft uses audio levels. Review the timing by ear.\n",
  )
}

///|
async fn run(
  locale : @ui.Locale,
  path : String,
  output : String?,
  audio_path? : String,
  annotation? : (@ass.Guide, Map[String, String]),
) -> Unit {
  let text = @fs.read_text(path) catch {
    err => {
      stop(
        locale.pick("读取失败", "読み込み失敗", "Read failed") +
        " " +
        path +
        "\n\{err}",
        1,
      )
      return
    }
  }
  let audio = if audio_path is Some(wav) {
    let data = @fs.read_binary(wav) catch {
      err => {
        let hint = locale.pick(
          "读取失败", "読み込み失敗", "Read failed",
        )
        stop("\{hint} · \{wav}\n\{err}", 1)
        return
      }
    }
    match @audio.decode_wav(data) {
      Err(code) => {
        stop(locale.reason(code) + " · " + wav, 1)
        return
      }
      Ok(audio) => Some(audio)
    }
  } else {
    None
  }
  let (project, report) = match @moonkara.from_lrc(text) {
    Err(_) if audio is Some(wave) && @moonkara.looks_untimed(text) =>
      match @moonkara.draft_plain(text, wave) {
        Ok(song) => (song, draft_report(locale, song.cues.length(), 0, 0))
        Err(reason) => {
          stop(locale.plain_error(reason), 1)
          return
        }
      }
    Err(error) => {
      stop(locale.diagnostic(error), 1)
      return
    }
    Ok(project) if audio is Some(wave) => {
      let draft = project.draft(wave)
      (
        draft.project,
        draft_report(locale, draft.estimated, draft.kept, draft.skipped),
      )
    }
    Ok(project) => (project, "")
  }
  guard output is Some(dest) else {
    let n = project.cues.length()
    let timed = project.timed_count()
    @stdio.stdout.text.write(
      locale.pick(
        "检查通过，共 \{n} 行，逐字 \{timed} 行",
        "チェック完了、\{n} 行（単語タイミング付き \{timed} 行）",
        "OK · \{n} lines · \{timed} with word timing",
      ) +
      "\n",
    )
    return
  }
  let name = dest.to_lower()
  guard name.has_suffix(".lrc") || name.has_suffix(".ass") else {
    stop(
      locale.pick(
        "请指定 .ass 或 .lrc 文件", ".ass または .lrc を指定してください",
        "Choose an .ass or .lrc file",
      ),
      2,
    )
    return
  }
  let result = if name.has_suffix(".lrc") {
    project.to_lrc()
  } else if annotation is Some((guide, dictionary)) {
    @ass.render(project.cues, settings=@ass.defaults(guide~), dictionary~)
  } else {
    project.to_ass()
  }
  write_result(locale, dest, result, report)
}

///|
async fn write_result(
  locale : @ui.Locale,
  dest : String,
  result : String,
  report : String,
) -> Unit {
  @fs.write_text(dest, result, create_mode=CreateNew) catch {
    err => {
      let hint = locale.pick(
        "无法创建输出文件，请检查目录并使用新文件名", "出力先のフォルダーを確認し、新しいファイル名を指定してください",
        "Cannot create output. Check the directory and use a new filename",
      )
      stop("\{hint} · \{dest}\n\{err}", 1)
      return
    }
  }
  @stdio.stdout.text.write(
    report +
    locale.pick("已导出", "書き出しました", "Exported") +
    " " +
    dest +
    "\n",
  )
}

///|
async fn render_saved(
  locale : @ui.Locale,
  file : String,
  dest : String,
) -> Unit {
  guard local_path(file) &&
    local_path(dest) &&
    dest.to_lower().has_suffix(".ass") else {
    stop(locale.help(), 2)
    return
  }
  let msg = locale.pick(
    "无法打开项目，请使用有效的 MoonKara 项目文件（最大 16 MiB）。",
    "16 MiB 以内の有効な MoonKara プロジェクトを選んでください。",
    "Choose a valid MoonKara project up to 16 MiB.",
  )
  guard (@fs.kind(file) catch { _ => @fs.Unknown }) is Regular &&
    (@fs.file_size(file) catch { _ => 16777217L }) <= 16777216L else {
    stop(msg, 1)
    return
  }
  let input = @fs.read_text(file) catch {
    _ => {
      stop(msg, 1)
      return
    }
  }
  guard @workspace.decode_mix(input) is Ok(mix) else {
    stop(msg, 1)
    return
  }
  if mix.tracks.any(t => t.visible && !(t.session.settings.guide is Off)) &&
    load_lexicon(locale) is Err(reason) {
    stop(reason, 1)
    return
  }
  let tracks : Array[@ass.Track] = []
  for t in mix.tracks {
    if !t.visible {
      continue
    }
    let s = t.session
    guard @reading.dictionary(s.readings) is Ok(dictionary) else {
      stop(msg, 1)
      return
    }
    tracks.push({ cues: s.song.cues, settings: s.settings, dictionary, })
  }
  write_result(locale, dest, @ass.render_tracks(tracks), "")
}

///|
async fn load_lexicon(locale : @ui.Locale) -> Result[Unit, String] {
  guard @env.get_env_var("MOONKARA_LEXICON") is Some(file) && !file.is_empty() else {
    return Ok(())
  }
  let source = @fs.read_text(file) catch {
    _ =>
      return Err(
        locale.pick(
          "扩展词典读取失败", "拡張辞書を読み込めません", "Cannot read extended dictionary",
        ) +
        " · " +
        file,
      )
  }
  guard @reading.install_lexicon(source) is Ok(_) else {
    return Err(
      locale.pick(
        "扩展词典格式错误", "拡張辞書の形式が無効です", "Invalid extended dictionary",
      ) +
      " · " +
      file,
    )
  }
  Ok(())
}

///|
async fn main {
  let args = @env.args()[1:]
  let (locale, rest) = match args {
    ["--lang", "zh", .. rest] => (@ui.Zh, rest)
    ["--lang", "ja", .. rest] => (@ui.Ja, rest)
    ["--lang", "en", .. rest] => (@ui.En, rest)
    _ => (@ui.Zh, args)
  }
  match rest {
    [] | ["-h"] | ["--help"] => @stdio.stdout.text.write(locale.help())
    ["check", path] => run(locale, path, None)
    ["render", path, output] => render_saved(locale, path, output)
    ["batch", .. args] => batch_command(locale, args)
    ["burn", media, subtitles, output] =>
      export_media(locale, media, Burn(subtitles), output)
    ["extract", media, output] => export_media(locale, media, Extract, output)
    ["guide", path, output, mode, .. extra] if extra.length() <= 1 => {
      let guide = match mode {
        "hira" => @ass.Hiragana
        "kata" => @ass.Katakana
        "romaji" => @ass.Romaji
        "ruby" => @ass.Ruby
        _ => {
          stop(locale.help(), 2)
          return
        }
      }
      guard output.to_lower().has_suffix(".ass") else {
        stop(locale.help(), 2)
        return
      }
      if load_lexicon(locale) is Err(hint) {
        stop(hint, 1)
        return
      }
      let data = if extra is [file] {
        @fs.read_text(file) catch {
          _ => {
            stop(
              locale.pick(
                "词典读取失败", "辞書の読み込みに失敗しました",
                "Cannot read dictionary",
              ) +
              " · " +
              file,
              1,
            )
            return
          }
        }
      } else {
        ""
      }
      match @reading.dictionary(data) {
        Err(line) => stop(locale.bad_dictionary(line), 1)
        Ok(dict) => run(locale, path, Some(output), annotation=(guide, dict))
      }
    }
    ["convert", path, output] => run(locale, path, Some(output))
    ["align", path, wav, output] =>
      run(locale, path, Some(output), audio_path=wav)
    _ => stop(locale.help(), 2)
  }
}
