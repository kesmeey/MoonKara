# 批量导出 ASS 字幕

同一组演唱视频需要统一字幕时，可以让 MoonKara 一次处理多个普通或增强型 LRC。每首歌保留自己的时间和歌词。已有逐字标记会使用所选效果，只有行首时间的歌词按整行显示。无需音频或模型。

## 试用日语示例

在项目根目录的 PowerShell 中运行以下命令。已构建过的工作台可以跳过第一行。

```powershell
.\dev.ps1 -Build
.\dist\MoonKara.exe batch --preset sakura .\output\春 .\examples
```

输出目录会自动创建。打开 `output\春\hoshi.ass` 和 `output\春\hoshi.kara.ass`，可以对比同一首歌的逐行版和逐字版。想改用另一套模板时，请换一个输出目录。

```powershell
.\dist\MoonKara.exe --lang ja batch --preset aurora .\output\夜 .\examples\hoshi.lrc .\examples\hoshi.kara.lrc
```

- `--lang` 放在 `batch` 前，支持 `zh`、`ja` 和 `en`。它只改变命令行报告的语言。
- `--preset` 支持 `starlight`（星光，默认）、`sakura`（樱花）和 `aurora`（极光）。详见[字幕模板](styles.md)。
- 将输出目录写在输入文件之前。可混合指定多个本地文件和文件夹。每个文件夹仅读取本层可见的 `.lrc` 文件，不区分扩展名大小写。含空格的路径请加引号。

## 套用工作台样式

在工作台中调整字幕位置、字号、颜色、逐字效果和注音，在“样式”中补充人名或特殊唱法，再从“项目”菜单[导出项目文件](session.md)。假设文件保存在 `春の歌.moonkara.json`，可运行以下命令。

```powershell
.\dist\MoonKara.exe batch --style ".\春の歌.moonkara.json" .\output\演奏会 .\examples
```

`--style` 和 `--preset` 二选一。程序会校验完整的项目文件（最多 16 MiB），只采用其中的字幕样式和自定义读音。项目中的歌词、时间与界面语言不影响输入文件。启用注音时，可通过 `MOONKARA_LEXICON` 加载[扩展词典](dictionary.md)，项目中的自定义读音优先。

## 检查结果

每个输入分别报告结果，最后给出成功和失败数量。输出文件与输入同名，扩展名改为 `.ass`。

- 如果不同目录下有同名歌曲，或同一首歌被重复指定，会跳过所有冲突项。比较文件名时忽略大小写。请分批导出到不同目录。
- 如果目标已存在，会保留原文件并报告失败。个别歌词格式错误时，报告会指出原始行号，其余文件继续处理。
- 退出码 `0` 表示全部成功，`1` 表示存在失败或无法使用所选样式、词典或输出目录，`2` 表示参数错误。可在 PowerShell 中查看 `$LASTEXITCODE`。

运行 `moon test cmd/main --target native` 可复测批量导出、同名保护、错误处理和样式复用。
