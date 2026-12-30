# MoonKara

MoonKara 是用 MoonBit 开发的离线卡拉 OK 字幕工具。导入纯文本、普通 LRC 或增强型 LRC 后，可以从音频生成逐字时间，在波形上校准，对照视频检查字幕位置，再导出 ASS 字幕、LRC 或项目文件。工作台和命令行均提供中文、日语和英语界面。声学模型和注音目前面向日语。

移植设计参考了 [MiliKara](https://github.com/BilyHurington/MiliKara)（[MIT](tools/windows/MiliKara.LICENSE.txt)）。歌词解析、日语读音、音频预处理、分轨信号处理、CTC 对齐、时间校准和字幕渲染逻辑用 MoonBit 实现。可选的人声分离、日语歌声和朗读模型通过 ONNX Runtime Web 在浏览器本地运行。命令行可调用 FFmpeg 烧录视频。

MoonKara 源代码采用 [MIT 许可证](LICENSE)。第三方模型、词典、工具和依赖遵循各自的许可证。

## 演示曲《ラムネの月》

[![《ラムネの月》副歌片段，歌词随演唱逐字变色，汉字上方显示振假名](examples/ramune/chorus.webp)](https://github.com/kesmeey/MoonKara/releases/tag/demo-ramune-v1)

[下载歌声版 MP4](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune.mp4) · [下载伴奏版 MP4](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune-karaoke.mp4) · [完整离线演示包](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/MoonKara-Ramune.zip) · [歌词、乐谱与制作说明](examples/ramune/)

这首 50 秒的日语短歌专为 MoonKara 创作。上图是第 24 秒开始的副歌。时间点取自乐谱，逐字扫光、渐变和振假名由 MoonKara 生成。合成歌声采用 Sinsy，[声库署名与许可](examples/ramune/CREDITS.txt)随素材提供。

**自己试一遍**　解压演示包，用 Edge 或 Chrome 打开 `MoonKara.html`。点“项目” → “打开项目”，选择 `ramune.moonkara.json`，再载入 `ramune-editor.mp4`。拖到第 24 秒，试着调整「からん　からん」两次响声之间的时间。已克隆仓库的用户也可以直接载入 [示例项目](examples/ramune/ramune.moonkara.json) 和 [MP3](examples/ramune/ramune.mp3) 试听。

## Live 现场模式

在工作台打开逐行歌词和现场录音，点 **现场**。可直接扫描拖音、间奏里的喊声、欢呼和其他人声，以及疑似合唱或主唱变化。混响抑制可调强度，可试听或另存 WAV，保留原音轨。

导入同一场演出的分离人声，或在工作台完成人声分离，再载入日语歌声模型。**双路对齐**会逐句比较原声和分离人声，列出逐字时间差。可试听两路、手选结果、确认行尾建议或另存双轨对照项目。两路都失败时保留已有打点，缺少打点的行会结合相邻歌词重试，仍无法匹配时提供估算值供复听。现场人声标记用于辅助复听，无法辨认歌手身份。

不同版本的歌词对不上时，先用 [跨版本匹配](docs/edition.md) 重新定位，再试听重复唱段、停顿拆句和疑似缺词区间。重定位需要本地日语歌声模型。只查缺词与停顿可直接用音频。

在 [管理轨道 → 主唱与应答](docs/roles.md) 中可以拆出独立声部，分别绑定同源 WAV，单独打轴、同时变色。伴奏同步检查会结合波形与音量包络。模型准备、时间锁、差异阈值及命令行操作见 [Live 使用说明](docs/live.md)。

## 从校准到交付

打开[双行演示项目](examples/ramune/ramune-stage.moonkara.json)，再载入[演示录音](examples/ramune/ramune.mp3)。从头播放可以看到倒计时，跳到第 27 秒可以同时看到两行歌词、振假名和罗马音。第五行已锁定，适合测试跨副歌重对齐。

- **改音与锁定**　选中原词即可只改此次读音，也可以更新本轨词典。锁定的行会把局部重对齐分成互不占用时间的几段。重复句可以参考另一遍的节奏。
- **样式**　调整声部配色、渐变中间色、双描边、双行交替和开唱提示。
- **交付**　选择第二条音轨检查偏移与漂移，预检字体和行宽，导出 SRT、WebVTT 或项目文件。
- **MoonKara Export**　Windows 便携包的导出窗口调用 MoonBit 命令行与 FFmpeg，可抽检实际字幕像素，并输出原唱、伴奏、保留和声、无字幕视频及透明 MOV 字幕轨。保留和声版需要提供伴奏与独立和声文件。

详细步骤见[音轨诊断、字幕质检与多版本导出](docs/production.md)。旧版演示 ZIP 中的工作台保持发布时的版本，体验新功能请使用当前源码构建的工作台或新版便携包。

## 打开离线工作台

已取得 [Windows x64 便携包](docs/windows.md)的用户，完整解压后双击 **MoonKara Studio.exe**，或直接打开 `app/MoonKara.html`。本机需有 Edge 或 Chrome。

从源码构建时，Windows 使用 [MoonBit 工具链](https://www.moonbitlang.com/download/)、MSVC、Windows SDK 和 Node.js。在项目根目录打开 PowerShell，运行以下命令。

```powershell
.\dev.ps1 -Build
Start-Process .\dist\MoonKara.html
```

生成的单文件工作台可直接在浏览器打开，无需启动服务。歌词和音频只在本机处理。工作台会尝试自动保存一份浏览器草稿。**需要长期保留时，请从“项目”导出项目文件并单独保存音源**。详见[项目保存与恢复](docs/session.md)。

1. **试播日语示例。** 页面内置[《星の帰り道》逐字版](examples/hoshi.kara.lrc)，打开后可以静音播放并查看扫光。点选歌词行或下方单元可以定位。
2. **载入音视频。** 选择 WAV、MP3、FLAC、M4A 或带声音的视频。打开可解码的 MP4、WebM 等视频后可直接在原画面上预览字幕。点“原视频”切换到夜景背景，仍可试听同一音轨。详见[导入、同步预览和提取音轨](docs/media.md)。
3. **对齐歌词。** 没有时间标签时，点“纯文本”粘贴歌词，或导入 UTF-8 [TXT](examples/hoshi.txt)，选择“按音量估算”或加载模型后“对齐整首歌”。[整曲对齐](docs/plain.md)成功后可一次撤销。已有[逐行 LRC](examples/hoshi.lrc)时，点“日语声学对齐”可以重试待打点和估算行。整首歌偏早或偏晚时，把进度条移到开唱处，点“首行移到此处”。
4. **找到需要复听的地方。** 点[复核](docs/review.md)，按时间边界、静音、声学证据或待打点筛选，点击一条提示跳到对应歌词。橙点只提示检查，停顿与和声也可能触发。只有几行对不准时，可用[局部重对齐](docs/realign.md)指定行号和音频范围，保留其他行的时间。
5. **试听与调整。** 打开“单行循环”，将[波形时间轴](docs/timeline.md)放大到 2×、4× 或 8×，拖动分界线。方向键每次移动 10 毫秒，按住 Shift 则移动 1 毫秒。普通 LRC 可以边听边按 T 手动打点。相邻单元共享边界，每次调整都可以撤销。
6. **设置样式与保存。** 点“样式”预览[星光、樱花和极光模板](docs/styles.md)，选择连续扫光、逐字跳色或当前字高亮。点“字幕位置”，在画面九宫格中选定位置。点“LRC”保存时间，点“导出 ASS”保存带位置和样式的字幕。预览背景不会写进字幕，浏览器与播放器的字体和断行可能略有差异。

## 多轨歌词与振假名

点“项目”导入[《星の帰り道》双轨示例](examples/hoshi-duet.moonkara.json)，即可静音预览带振假名的主歌词和上方的和声。也可以在“管理轨道”中添加译文、对唱或自己的 LRC，最多同时编辑四条歌词轨。各轨共用播放进度，可独立设置时间、位置、效果和读音。点放大镜预览查找替换，应用后可一次撤销。

点“样式”后将日语注音选为[逐词振假名](docs/ruby.md)。汉字上方或下方会显示对应的假名，复合词可以共用一组读音。相邻注音会自动留白，平假名跟随对应歌词扫光、跳色或高亮，原有打点保持不变。展开“描边、阴影与渐变”可设置文字轮廓、阴影、淡入淡出时长和逐字渐变终色。

“导出 ASS”会合并所有可见轨道，“LRC”只导出当前轨的时间和文字。要保留全部可编辑内容，请导出项目文件。分轨操作与查找替换的限制见[多轨编辑](docs/tracks.md)。

## 日语注音

工作台可在歌词上方或下方显示整行平假名、片假名或罗马音。内置小型歌词词表优先匹配复合词，未识别的汉字保留原文。人名、多音词和特殊唱法可以在“样式”里手动指定。词典使用 UTF-8，每行写原文和假名，中间用一个制表符分隔。

```text
明日へ	あすえ
夜空	よぞら
```

自定义词条优先于内置读音。项目文件包含自定义词典与样式，导出的 LRC 只包含歌词和时间。跨项目复用的词条可另存为 TSV。运行 `.\setup-dictionary.ps1` 后重新构建，可在工作台和 `guide` 命令使用含 121,415 个词形的 [IPADIC 扩展词典](docs/dictionary.md)。

## 选装人声分离与日语声学对齐

首次安装需要网络、PowerShell 7、Node.js 22 和 curl。按需运行安装脚本，最后执行一次 `.\dev.ps1 -Build`。脚本会核对文件哈希并复用已安装的文件。模型保存在 `models/`，不进入 Git 或 HTML。

| 用途 | 安装脚本 | 工作台中选择的文件 |
| --- | --- | --- |
| [人声分离](docs/separation.md)，可切换试听并导出双轨 | `.\setup-separation.ps1` | 同时选取 `models/spleeter` 下的两个 ONNX 文件 |
| [NextFire 日语歌声](docs/singing.md)，CC BY-NC-SA 4.0，仅限非商业用途 | `.\setup-singing.ps1` | `models/nextfire-ja.onnx` |
| [Kaiwa 日语朗读](https://huggingface.co/shrippen/kaiwa-kana-ctc/tree/99dd836ea672ee18abc88c7d6bb54fbbd187835b) | `.\setup-acoustic.ps1` | `models/kaiwa-kana-ctc.onnx` |

处理有伴奏的日语歌时，可用以下组合。

```powershell
.\setup-dictionary.ps1
.\setup-separation.ps1
.\setup-singing.ps1
.\dev.ps1 -Build
Start-Process .\dist\MoonKara.html
```

用 Chrome 打开工作台并载入匹配的音频。有伴奏时可先点“人声分离”，分离完成后点“使用人声校准”。没有时间标签时用[纯文本模式](docs/plain.md)处理整首歌。已有逐行 LRC 时，进入“日语声学对齐”选择模型，先对齐选中行，试听后再处理其余未标注行及估算行。英文按词处理，特殊读法可指定假名。任务运行时关闭对话框会取消整批修改。任务完成后可以撤销，也可以点“释放模型”回收内存。

逐行 LRC 模式每行分析到下一个不同的行首，最长 12 秒，遇到空时间标签或音频末尾时提前截止。MoonBit 将相应窗口重采样为 16 kHz 单声道，提取模型输出的最优 CTC 路径，再映射回原文。复合词如「帰り道」整体计时。未识别的读音会列出歌词序号，方便在词典里补正。拖音、和声和伴奏都可能影响结果，建议试听校准。可用[本地评测脚本](docs/singing.md#用自己的录音评测)比较起点误差。

## 命令行

```powershell
.\dist\MoonKara.exe --lang ja check examples/hoshi.kara.lrc
.\dist\MoonKara.exe convert examples/hoshi.kara.lrc hoshi.ass
.\dist\MoonKara.exe batch --preset sakura output examples
.\dist\MoonKara.exe extract source.mp4 soundtrack.wav
.\dist\MoonKara.exe align examples/hoshi.txt soundtrack.wav plain-draft.lrc
.\dist\MoonKara.exe align examples/hoshi.lrc vocals.wav draft.lrc
.\dist\MoonKara.exe guide examples/hoshi.kara.lrc guide.ass hira
.\dist\MoonKara.exe guide examples/hoshi.kara.lrc ruby.ass ruby
.\dist\MoonKara.exe render examples/hoshi-duet.moonkara.json duet.ass
.\dist\MoonKara.exe burn vocals.wav guide.ass song.mp4
```

- [`batch`](docs/batch.md) 为多个 LRC 或整个目录批量导出 ASS。可用 `--preset` 选模板，也可用 `--style 项目文件` 套用工作台中保存的样式、字幕位置和自定义读音。
- `extract` 通过 FFmpeg 提取第一个音轨，输出 44.1 kHz 双声道 16 位 PCM WAV。
- `align` 接受纯文本或 LRC，使用 WAV 音量估算时间。`align` 和 `convert` 可输出 `.lrc` 或 `.ass`。声学模型入口位于工作台。
- `guide` 支持逐词振假名 `ruby` 或整行注音 `hira`、`kata`、`romaji`。可在命令末尾追加词典路径，例如 `words.tsv`。
- `render` 根据项目文件中保存的位置、样式和读音，将可见轨道合并成一份 ASS。支持旧版单轨和新版多轨项目。
- `burn` 接受本地视频或 WAV、ASS 和新的 MP4 路径。WAV 模式生成 1080p 深色背景。请自备匹配的录音或视频，并安装带 libass、libx264 和 AAC 的 FFmpeg。程序优先读取 `MOONKARA_FFMPEG` 环境变量，否则从 PATH 查找。也可以在 `.tools/ffmpeg.path` 写入可执行文件的完整路径，再运行 `.\dev.ps1`。

输出不会覆盖已有文件。语言选项放在子命令前，支持 `zh`（默认）、`ja` 和 `en`。退出码 0 表示成功，1 表示文件或内容错误，2 表示参数错误。

## 时间和格式约定

- 支持一行多个起始时间和同时开唱的多行歌词。没有明确结束标签的普通行显示至下一不同起点，最长 4 秒。单独的空时间标签用作前一句的截止点，转换与保存时会保留。
- 同时接受 `[mm:ss.xx]` 和紧凑写法 `[mmss.xx]`，小数部分可有 1 至 3 位，导出统一为带冒号的毫秒格式。无标签整曲对齐时，个别行失败会留在复核列表，其余行可正常保存。
- 增强型 LRC 采用绝对时间。例如 `[00:01.000]<00:01.160>夜<00:01.500>空<00:02.000>に<00:03.000>` 从 1 秒显示，1.16 秒开始扫光，3 秒结束。逐字时间须递增。多次重复的行请分别填写逐字时间。
- 明确的行尾标签优先。省略行尾时沿用普通行结束时间。若最后一个单元起点已达到或超出该时间，则给末单元预留 1 秒。
- 文件中的 `[offset:+200]` 表示提前 200 毫秒，只在导入时应用一次。工作台“整体偏移”输入正数表示向后移动，负数表示提前。LRC 导出使用校准后的绝对毫秒，省略原文件元数据和不含时间的空行。
- 音频估算使用单声道或双声道 WAV 的 10 毫秒均方根振幅，在普通行的显示窗口内寻找有声段和音量低谷。日语拗音组合处理，汉字按字保留，拉丁字母按词分组。已有逐字时间保持原样，证据不足的行保留逐行时间。伴奏、连唱和长音都可能影响判断，请试听校对。
- ASS 输出以厘秒计时。每个边界独立取整以避免误差累积。歌词中的花括号和反斜杠会转成全角字符，避免被播放器当成 ASS 指令。

## 开发与测试

核心库入口为 [project.mbt](project.mbt)，时间估算见 [alignment.mbt](alignment.mbt)，单元修改与整体平移见 [editing.mbt](editing.mbt)。

| 模块 | 职责 |
| --- | --- |
| [lyrics/lrc](lyrics/lrc) 与 [lyrics/units](lyrics/units) | 解析时间标签、报告原始行号、划分显示单元 |
| [audio](audio) | 解码 WAV、提取音量包络、估计时间边界 |
| [plain.mbt](plain.mbt) | 解析纯文本、整曲分块推理与全局路径回溯 |
| [review.mbt](review.mbt) 与 [realign.mbt](realign.mbt) | 检查逐字时间与声学证据，限定重新对齐的行和音频范围 |
| [workspace](workspace) | 版本化单轨和多轨项目文件、位置和样式校验 |
| [text_edit.mbt](text_edit.mbt) | 继承时间轴的平行歌词与保留打点的文字替换 |
| [separation](separation) | STFT、双轨掩码、波形重建与后台推理 |
| [timeline_edit.mbt](timeline_edit.mbt) | 逐字打点、边界拖动与最短持续时间检查 |
| [lyrics/reading](lyrics/reading) | 日语词典、假名规范化和罗马音 |
| [align/ctc](align/ctc) 与 [acoustic.mbt](acoustic.mbt) | Viterbi 路径搜索、得分校验与歌词时间映射 |
| [timeline](timeline) 与 [subtitle/ass](subtitle/ass) | 编排时间轴、生成 ASS 样式与扫光事件 |
| [cmd/main](cmd/main) 与 [ui](ui) | Native 命令行、三语诊断 |
| [studio](studio) | MoonBit JS 工作台、浏览器接口、离线打包与回归检查 |

Windows 终端先运行 `.\dev.ps1` 激活工具链。脚本优先使用 `.tools\moonbit`，也可使用系统安装的版本。运行 `.\dev.ps1 -Code` 可用同一套工具链启动 VS Code。开发环境使用 `moon 0.1.20261207`、`moonc v1.0.0-rc2+ca74ebe6d` 和 Node.js 22。

```powershell
moon fmt --check
foreach ($target in 'native', 'wasm-gc', 'js') {
    moon check --target $target --deny-warn
    moon test --target $target
}
node studio/build.mjs
node studio/smoke.mjs
```

单独构建工作台只需要 MoonBit 和 Node.js，产物位于 `_build/MoonKara.html`。运行 `node studio/build.mjs --lite` 可跳过扩展词典和可选的 [ONNX Runtime Web](https://onnxruntime.ai/docs/tutorials/web/) 资源。浏览器回归检查使用 Chrome，可通过环境变量 `CHROME_BIN` 指定可执行文件路径。轻量版测试不需要下载模型。

安装[可选的浏览器测试依赖](docs/plain.md#在本机复测)后，运行 `node studio/zoom_test.mjs` 检查缩放、播放跟随和触屏操作，运行 `node studio/session_test.mjs` 检查项目恢复。使用真实模型和自己的日语录音时，参见[局部重对齐回归测试](docs/realign.md#开发验证)。

本机具备 FFmpeg 时，运行 `node studio/video_test.mjs` 可自动生成临时测试片段，检查横竖屏画面、播放同步、循环、九宫格定位和 ASS 导出。构建完成后在 Windows PowerShell 7 运行 `.\package-windows.ps1` 可生成并校验[便携包](docs/windows.md)。

运行 `node studio/tracks_test.mjs` 可复测复合词的振假名、样式设置、跨轨撤销隔离、查找替换、多轨保存与导出以及三语窄屏布局。
