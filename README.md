# MoonKara

MoonKara 用 MoonBit 处理卡拉 OK 歌词的时间轴。导入普通或增强型 LRC 后，可以跟着音频调整每个单元的起止时间，导出带扫光的 ASS 字幕和可继续编辑的 LRC。工作台和命令行共用一套处理逻辑，均支持中文、日语和英语。

移植设计参考了 [MiliKara](https://github.com/BilyHurington/MiliKara)（MIT）。当前版本支持歌词导入、时间估算、人工校准和字幕导出。尚未接入语音模型、人声分离、自动注音或视频烧录。

## 打开离线工作台

Windows 使用 [MoonBit 工具链](https://www.moonbitlang.com/download/)、MSVC、Windows SDK 和 Node.js。在项目根目录打开 PowerShell，运行以下命令。

```powershell
.\dev.ps1 -Build
Start-Process .\dist\MoonKara.html
```

生成的单文件工作台可以直接在浏览器打开，无需启动服务。歌词和音频只在本机处理。**关闭页面前请导出 LRC**，编辑历史只保存在当前页面中。

1. **试播日语示例。** 页面内置[《星の帰り道》逐字版](examples/hoshi.kara.lrc)，打开后可以静音播放并查看扫光。点选歌词行或下方单元可以定位。
2. **校准自己的歌词。** 通过“导入歌词”打开 UTF-8 LRC，或点“编辑文本”粘贴。载入对应的 16 位 PCM WAV 文件。将进度条拖到第一句开唱的位置，点“首行移到此处”即可整体校准。
3. **调整逐字时间。** 若使用[逐行版](examples/hoshi.lrc)等普通 LRC，可点“估算逐字时间”生成草稿。试听后选中单元，输入起止毫秒并点“更新单元”。相邻单元共享边界。黄色下划线表示正在播放的单元，紫色表示选中的单元。
4. **保存。** 点“LRC”保存校准后的时间标签，点“导出 ASS”生成字幕。预览中的夜景仅用于试听，ASS 文件只包含字幕。预览使用浏览器排版，播放器中的字体、断行和扫光效果可能略有不同。

## 命令行

```powershell
.\dist\MoonKara.exe --lang ja check examples/hoshi.kara.lrc
.\dist\MoonKara.exe convert examples/hoshi.kara.lrc hoshi.ass
.\dist\MoonKara.exe align examples/hoshi.lrc vocals.wav draft.lrc
```

第三条命令需要自备与歌词匹配的录音，建议使用人声轨。输出扩展名可选 `.lrc` 或 `.ass`，已有文件不会被覆盖。语言选项放在子命令前，支持 `zh`（默认）、`ja` 和 `en`。退出码 0 表示成功，1 表示文件或内容错误，2 表示参数错误。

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

单独构建工作台只需要 MoonBit 和 Node.js，产物位于 `_build/MoonKara.html`。浏览器回归检查使用 Chrome，可通过环境变量 `CHROME_BIN` 指定可执行文件路径。
