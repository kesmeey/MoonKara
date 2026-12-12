# MoonKara

MoonKara 用 MoonBit 处理卡拉 OK 歌词的时间轴。导入普通或增强型 LRC 后，可以跟着音频调整每个单元的起止时间，导出带扫光的 ASS 字幕和可继续编辑的 LRC。工作台和命令行共用一套处理逻辑，均支持中文、日语和英语。

移植设计参考了 [MiliKara](https://github.com/BilyHurington/MiliKara)（MIT）。歌词解析、日语读音、音频预处理、分轨信号处理、CTC 对齐、时间校准和字幕渲染逻辑用 MoonBit 实现。可选的人声分离、日语歌声和朗读模型通过 ONNX Runtime Web 在浏览器本地运行。命令行可调用 FFmpeg 烧录视频。

## 打开离线工作台

Windows 使用 [MoonBit 工具链](https://www.moonbitlang.com/download/)、MSVC、Windows SDK 和 Node.js。在项目根目录打开 PowerShell，运行以下命令。

```powershell
.\dev.ps1 -Build
Start-Process .\dist\MoonKara.html
```

生成的单文件工作台可以直接在浏览器打开，无需启动服务。歌词和音频只在本机处理。**关闭页面前请导出 LRC**，编辑历史只保存在当前页面中。

1. **试播日语示例。** 页面内置[《星の帰り道》逐字版](examples/hoshi.kara.lrc)，打开后可以静音播放并查看扫光。点选歌词行或下方单元可以定位。
2. **校准自己的歌词。** 通过“导入歌词”打开 UTF-8 LRC，或点“编辑文本”粘贴。载入对应的 16 位 PCM WAV 文件。将进度条拖到第一句开唱的位置，点“首行移到此处”即可整体校准。
3. **选择对齐方式。** [逐行版](examples/hoshi.lrc)等普通 LRC 可用“估算逐字时间”按音量生成草稿。若已安装日语模型，可以直接点“日语声学对齐”。两种方法都会跳过已有逐字时间的行。要换一种方法比较结果，请先撤销。
4. **试听与调整。** 打开“单行循环”，拖动[波形时间轴](docs/timeline.md)上的分界线。方向键每次移动 10 毫秒，按住 Shift 则移动 1 毫秒。普通 LRC 可以边听边按 T 手动打点。相邻单元共享边界，每次调整都可以撤销。
5. **设置样式与保存。** 点“样式”选择读音、字号和扫光前后的颜色。点“LRC”保存校准时间，点“导出 ASS”保存带样式的字幕。预览夜景不会写进字幕，浏览器与播放器的字体和断行可能略有差异。

## 日语注音

工作台在歌词上方显示整行平假名、片假名或罗马音。内置小型歌词词表优先匹配复合词，未识别的汉字保留原文。人名、多音词和特殊唱法可以在“样式”里手动指定。词典使用 UTF-8，每行写原文和假名，中间用一个制表符分隔。

```text
明日へ	あすえ
夜空	よぞら
```

自定义词条优先于内置读音。词典与样式保存在当前页面，导出的 LRC 只包含歌词和时间。需要长久复用的词条请另存为 TSV。运行 `.\setup-dictionary.ps1` 后重新构建，可在工作台和 `guide` 命令使用含 121,415 个词形的 [IPADIC 扩展词典](docs/dictionary.md)。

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

用 Chrome 打开工作台，导入逐行歌词并载入匹配的 16 位 PCM WAV。有伴奏时可先点“人声分离”，分离完成后点“使用人声校准”。进入“日语声学对齐”选择对应的模型，先对齐选中行，试听后再处理其余未标注行。任务运行时关闭对话框会取消整批修改。任务完成后可以撤销，也可以点“释放模型”回收内存。

每行分析到下一个不同的行首，最长 12 秒，遇到音频末尾时截断。MoonBit 将相应窗口重采样为 16 kHz 单声道，提取模型输出的最优 CTC 路径，再映射回原文。复合词如「帰り道」整体计时。未识别的读音会列出歌词序号，方便在词典里补正。拖音、和声和伴奏都可能影响结果，建议试听校准。可用[本地评测脚本](docs/singing.md#用自己的录音评测)比较起点误差。

## 命令行

```powershell
.\dist\MoonKara.exe --lang ja check examples/hoshi.kara.lrc
.\dist\MoonKara.exe convert examples/hoshi.kara.lrc hoshi.ass
.\dist\MoonKara.exe align examples/hoshi.lrc vocals.wav draft.lrc
.\dist\MoonKara.exe guide examples/hoshi.kara.lrc guide.ass hira
.\dist\MoonKara.exe burn vocals.wav guide.ass song.mp4
```

- `align` 使用音量估算。`align` 和 `convert` 可输出 `.lrc` 或 `.ass`。声学模型入口位于工作台。
- `guide` 输出带整行读音的 ASS，支持 `hira`、`kata`、`romaji`。可在命令末尾追加词典路径，例如 `words.tsv`。
- `burn` 接受本地视频或 WAV、ASS 和新的 MP4 路径。WAV 模式生成 1080p 深色背景。请自备匹配的录音或视频，并安装带 libass、libx264 和 AAC 的 FFmpeg。程序优先读取 `MOONKARA_FFMPEG` 环境变量，否则从 PATH 查找。也可以在 `.tools/ffmpeg.path` 写入可执行文件的完整路径，再运行 `.\dev.ps1`。

输出不会覆盖已有文件。语言选项放在子命令前，支持 `zh`（默认）、`ja` 和 `en`。退出码 0 表示成功，1 表示文件或内容错误，2 表示参数错误。

## 时间和格式约定

- 支持一行多个起始时间和同时开唱的多行歌词。普通行显示至下一不同起点，最长 4 秒，末行默认 4 秒。
- 增强型 LRC 采用绝对时间。例如 `[00:01.000]<00:01.160>夜<00:01.500>空<00:02.000>に<00:03.000>` 从 1 秒显示，1.16 秒开始扫光，3 秒结束。逐字时间须递增。多次重复的行请分别填写逐字时间。
- 明确的行尾标签优先。省略行尾时沿用普通行结束时间。若最后一个单元起点已达到或超出该时间，则给末单元预留 1 秒。
- 文件中的 `[offset:+200]` 表示提前 200 毫秒，只在导入时应用一次。工作台“整体偏移”输入正数表示向后移动，负数表示提前。LRC 导出使用校准后的绝对毫秒，省略原文件元数据和空行。
- 音频估算使用单声道或双声道 WAV 的 10 毫秒均方根振幅，在普通行的显示窗口内寻找有声段和音量低谷。日语拗音组合处理，汉字按字保留，拉丁字母按词分组。已有逐字时间保持原样，证据不足的行保留逐行时间。伴奏、连唱和长音都可能影响判断，请试听校对。
- ASS 输出以厘秒计时。每个边界独立取整以避免误差累积。歌词中的花括号和反斜杠会转成全角字符，避免被播放器当成 ASS 指令。

## 开发与测试

核心库入口为 [project.mbt](project.mbt)，时间估算见 [alignment.mbt](alignment.mbt)，单元修改与整体平移见 [editing.mbt](editing.mbt)。

| 模块 | 职责 |
| --- | --- |
| [lyrics/lrc](lyrics/lrc) 与 [lyrics/units](lyrics/units) | 解析时间标签、报告原始行号、划分显示单元 |
| [audio](audio) | 解码 WAV、提取音量包络、估计时间边界 |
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
