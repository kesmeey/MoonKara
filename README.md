# MoonKara

MoonKara 是用 MoonBit 开发的卡拉 OK 字幕工具。首版可以检查 UTF-8 编码的逐行 LRC 歌词，定位有问题的行，并导出 ASS 字幕。移植设计参考了 [MiliKara](https://github.com/BilyHurington/MiliKara)（MIT）。

## 试用日语示例

在 Windows 上，请准备 [MoonBit 工具链](https://www.moonbitlang.com/download/)、MSVC 和 Windows SDK。在项目根目录打开 PowerShell，运行以下命令。

```powershell
.\dev.ps1
moon run cmd/main -- --lang ja check examples/hoshi.lrc
moon run cmd/main -- convert examples/hoshi.lrc _build/hoshi-demo.ass
```

第一条 `moon` 命令会显示 `チェック完了、4 行`。第二条将[《星の帰り道》](examples/hoshi.lrc)导出到 `_build/hoshi-demo.ass`。再次导出请换一个文件名，已有文件会保留。保存正式字幕时，请把输出路径设在构建目录之外。

`--lang` 放在子命令前，支持中文（`zh`，默认）、日语（`ja`）和英语（`en`）。此选项只影响命令行提示，歌词保留原文。

## 时间轴规则

- 同一行可以写多个时间标签。同时开始的歌词按输入顺序分别导出。
- 每行显示到下一个不同的起始时间，最长 4 秒。末行默认显示 4 秒。
- 时间标签缺失、格式错误、出现 `offset` 或增强型 LRC 逐字时间标签时，检查会报告行号并阻止导出。
- 当前需要已有的逐行时间标签。音频自动对齐和逐字高亮尚未实现。

## 开发与测试

根包 `kesmeey/moonkara` 提供 `from_lrc` 和 `Project::to_ass`。文件读写和多语言提示集中在 Native 命令行入口，核心库可以独立测试。

| 目录 | 职责 |
| --- | --- |
| [lyrics/lrc](lyrics/lrc) | 解析时间标签、排序并报告原始行号 |
| [timeline](timeline) | 计算每行的起止时间 |
| [subtitle/ass](subtitle/ass) | 生成 ASS 样式和字幕事件，处理特殊字符 |
| [cmd/main](cmd/main) | 处理命令行参数、文件读写和三语提示 |

Windows 下每次打开 PowerShell 后，先运行 `.\dev.ps1`。它优先使用本地 `.tools\moonbit`，找不到时使用系统已安装的工具链。`.tools` 不纳入版本控制。运行 `.\dev.ps1 -Code` 可用同一环境启动 VS Code。

```powershell
moon fmt --check
moon check --deny-warn
moon test --target native
moon test --target wasm-gc
moon test --target js
moon build --release --target native
```

JavaScript 测试需要 Node.js。Windows 发布产物位于 `_build\native\release\build\cmd\main\main.exe`。本地验证使用 `moon 0.1.20261207` 和 `moonc v1.0.0-rc2+ca74ebe6d`。
