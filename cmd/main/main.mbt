///|
async fn stop(message : String, code : Int32) -> Unit {
  @stdio.stderr.text.write(message + "\n")
  @env.exit(code)
}

///|
async fn run(locale : Locale, path : String, output : String?) -> Unit {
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
  let project = match @moonkara.from_lrc(text) {
    Err(error) => {
      stop(locale.diagnostic(error), 1)
      return
    }
    Ok(project) => project
  }
  let n = project.cues.length()
  if output is Some(dest) {
    @fs.write_text(dest, project.to_ass(), create_mode=CreateNew) catch {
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
      locale.pick("已导出", "書き出しました", "Exported") +
      " " +
      dest +
      "\n",
    )
  } else {
    @stdio.stdout.text.write(
      locale.pick(
        "检查通过，共 \{n} 行",
        "チェック完了、\{n} 行",
        "OK · \{n} lines",
      ) +
      "\n",
    )
  }
}

///|
async fn main {
  let args = @env.args()[1:]
  let (locale, rest) = match args {
    ["--lang", "zh", .. rest] => (Zh, rest)
    ["--lang", "ja", .. rest] => (Ja, rest)
    ["--lang", "en", .. rest] => (En, rest)
    _ => (Zh, args)
  }
  match rest {
    [] | ["-h"] | ["--help"] => @stdio.stdout.text.write(locale.help())
    ["check", path] => run(locale, path, None)
    ["convert", path, output] => run(locale, path, Some(output))
    _ => stop(locale.help(), 2)
  }
}
