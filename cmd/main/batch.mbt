///|
priv enum BatchStyle {
  Builtin(@ass.Preset)
  Saved(String)
}

///|
priv struct BatchRequest {
  style : BatchStyle
  output : String
  inputs : Array[String]
}

///|
/// Recursive directory creation needs consistent separators on Windows.
/// Do not normalize away ".." across symlinks or change POSIX filenames.
fn batch_path(path : String) -> String {
  if @path.sep == '\\' {
    path.replace_all(old="/", new="\\")
  } else {
    path
  }
}

///|
fn batch_args(args : ArrayView[String]) -> BatchRequest? {
  let (style, rest) = match args {
    ["--preset", "starlight", .. rest] => (Builtin(Starlight), rest)
    ["--preset", "sakura", .. rest] => (Builtin(Sakura), rest)
    ["--preset", "aurora", .. rest] => (Builtin(Aurora), rest)
    ["--style", file, .. rest] if local_path(file) && !file.has_prefix("--") =>
      (Saved(file), rest)
    _ => (Builtin(Starlight), args)
  }
  guard rest is [output, .. inputs] &&
    local_path(output) &&
    !output.has_prefix("--") &&
    !inputs.is_empty() &&
    inputs.all(file => !file.has_prefix("--")) else {
    return None
  }
  Some({ style, output, inputs: inputs.to_owned(), })
}

///|
/// Session validation matches Studio. Only the style and custom readings
/// are used, never the project's own lyric track, playhead or language.
async fn batch_style(
  locale : @ui.Locale,
  style : BatchStyle,
) -> Result[(@ass.Style, Map[String, String]), String] {
  match style {
    Builtin(preset) => Ok((@ass.preset(preset), {}))
    Saved(file) => {
      let invalid = locale.pick(
          "请使用工作台导出的有效项目文件（最多 16 MiB）", "ワークスペースから書き出した有効なプロジェクトを指定してください（16 MiB 以下）",
          "Choose a valid project exported by Studio (up to 16 MiB)",
        ) +
        " · " +
        file
      guard (@fs.kind(file) catch { _ => @fs.Unknown }) is Regular &&
        (@fs.file_size(file) catch { _ => return Err(invalid) }) <= 16777216L else {
        return Err(invalid)
      }
      let source = @fs.read_text(file) catch { _ => return Err(invalid) }
      guard @workspace.decode(source) is Ok((session, dictionary)) else {
        return Err(invalid)
      }
      Ok((session.settings, dictionary))
    }
  }
}

///|
/// Collect names before any writes so conflicting entries all fail,
/// independent of input order or the host's case-sensitivity rules.
async fn batch_plan(
  locale : @ui.Locale,
  inputs : Array[String],
) -> Array[(String, Result[String, String])] {
  let files : Array[(String, Result[String, String])] = []
  let counts : Map[String, Int32] = Map([])
  let unreadable = locale.pick(
    "无法读取本地文件或目录", "ローカルのファイルまたはフォルダーを読み込めません",
    "Cannot read local file or directory",
  )
  let add = fn(file : String) {
    let name = @path.Path(file).basename()
    guard name.length() > 4 && name.to_lower().has_suffix(".lrc") else {
      files.push(
        (
          file,
          Err(
            locale.pick(
              "请选择 .lrc 文件", ".lrc ファイルを指定してください",
              "Expected an .lrc file",
            ),
          ),
        ),
      )
      return
    }
    let dest = name[:name.length() - 4].to_owned() + ".ass"
    let key = dest.to_lower()
    counts[key] = counts.get(key).unwrap_or(0) + 1
    files.push((file, Ok(dest)))
  }
  for path in inputs {
    if !local_path(path) {
      files.push((path, Err(unreadable)))
      continue
    }
    match (@fs.kind(path) catch { _ => @fs.Unknown }) {
      Regular => add(path)
      Directory => {
        let names = @fs.readdir(path, include_hidden=false, sort=true) catch {
          _ => {
            files.push((path, Err(unreadable)))
            continue
          }
        }
        let prior = files.length()
        for name in names {
          if name.to_lower().has_suffix(".lrc") {
            let file = batch_path("\{path}/\{name}")
            match (@fs.kind(file) catch { _ => @fs.Unknown }) {
              Regular => add(file)
              Directory => ()
              _ => files.push((file, Err(unreadable)))
            }
          }
        }
        if files.length() == prior {
          files.push(
            (
              path,
              Err(
                locale.pick(
                  "目录中没有 LRC 文件", "フォルダーに LRC ファイルがありません",
                  "No LRC files in directory",
                ),
              ),
            ),
          )
        }
      }
      _ => files.push((path, Err(unreadable)))
    }
  }
  files.map(item => {
    let (path, result) = item
    if result is Ok(name) && counts[name.to_lower()] > 1 {
      (
        path,
        Err(
          locale.pick(
            "多个输入的输出文件名相同", "出力ファイル名が重複しています",
            "Multiple inputs share this output name",
          ) +
          " · " +
          name,
        ),
      )
    } else {
      item
    }
  })
}

///|
/// One temporary file at a time. No partial output on write failure and
/// no replacement even if another process creates the destination later.
async fn batch_write(
  locale : @ui.Locale,
  input : String,
  dest : String,
  stage : String,
  settings : @ass.Style,
  dictionary : Map[String, String],
) -> Result[String, String] {
  let occupied = locale.pick(
      "输出已存在", "出力先が既に存在します", "Output already exists",
    ) +
    " · " +
    dest
  if (@fs.exists(dest) catch { _ => false }) {
    return Err(occupied)
  }
  let text = @fs.read_text(input) catch {
    _ =>
      return Err(
        locale.pick("读取失败", "読み込み失敗", "Read failed"),
      )
  }
  let project = match @moonkara.from_lrc(text) {
    Ok(song) => song
    Err(err) => return Err(locale.diagnostic(err))
  }
  let temporary = "\{stage}/next.ass"
  defer @fs.remove(temporary, allow_missing=true)
  try {
    @fs.write_text(
      temporary,
      @ass.render(project.cues, settings~, dictionary~),
      create_mode=CreateNew,
    )
    @fs.rename(temporary, dest, replace=false)
    Ok(dest)
  } catch {
    _ =>
      if (@fs.exists(dest) catch { _ => false }) {
        Err(occupied)
      } else {
        Err(
          locale.pick(
            "无法写入输出", "出力ファイルに書き込めません", "Cannot write output",
          ) +
          " · " +
          dest,
        )
      }
  }
}

///|
async fn batch_run(
  locale : @ui.Locale,
  request : BatchRequest,
  report : async (String, Result[String, String]) -> Unit,
) -> Result[(Int32, Int32), String] {
  let (settings, dictionary) = match batch_style(locale, request.style) {
    Ok(value) => value
    Err(err) => return Err(err)
  }
  if !(settings.guide is Off) && load_lexicon(locale) is Err(hint) {
    return Err(hint)
  }
  let plan = batch_plan(locale, request.inputs)
  guard plan.any(item => item.1 is Ok(_)) else {
    for item in plan {
      report(item.0, item.1)
    }
    return Ok((0, plan.length()))
  }
  let output = batch_path(request.output)
  let stage = try {
    @fs.mkdir(output, recursive=true, allow_existing=true)
    staging_directory(output)
  } catch {
    _ =>
      return Err(
        locale.pick(
          "无法创建或写入输出目录", "出力フォルダーを作成または使用できません",
          "Cannot create or write output directory",
        ) +
        " · " +
        output,
      )
  }
  defer @fs.remove(stage)
  let mut exported = 0
  for item in plan {
    let (input, name) = item
    let result = match name {
      Err(err) => Err(err)
      Ok(file) => {
        let dest = batch_path("\{output}/\{file}")
        batch_write(locale, input, dest, stage, settings, dictionary)
      }
    }
    if result is Ok(_) {
      exported += 1
    }
    report(input, result)
  }
  Ok((exported, plan.length() - exported))
}

///|
async fn batch_command(locale : @ui.Locale, args : ArrayView[String]) -> Unit {
  guard batch_args(args) is Some(request) else {
    stop(locale.help(), 2)
    return
  }
  let result = batch_run(locale, request, async fn(input, status) {
    match status {
      Ok(dest) => {
        let done = locale.pick("已导出", "書き出しました", "Exported")
        @stdio.stdout.text.write("\{done} · \{input} → \{dest}\n")
      }
      Err(message) => {
        let failed = locale.pick("失败", "失敗", "Failed")
        @stdio.stderr.text.write("\{failed} · \{input} · \{message}\n")
      }
    }
  })
  match result {
    Err(err) => stop(err, 1)
    Ok((ok, failed)) => {
      @stdio.stdout.text.write(
        locale.pick(
          "批量导出完成，成功 \{ok}，失败 \{failed}。\n",
          "一括書き出し完了。成功 \{ok} 件、失敗 \{failed} 件。\n",
          "Batch complete. Exported \{ok}, failed \{failed}.\n",
        ),
      )
      if failed != 0 {
        @env.exit(1)
      }
    }
  }
}
