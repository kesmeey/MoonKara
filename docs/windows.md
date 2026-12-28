# Windows 便携版

## 打开工作台

1. 在 64 位 Windows 10 或 11 上将 `MoonKara-Windows-x64.zip` 完整解压。保留 `app`、`cli` 和 `examples` 子目录。
2. 双击 **MoonKara Studio.exe**。启动器优先用 Edge 或 Chrome 在独立窗口中打开本地工作台。其他浏览器会尝试按系统的 HTML 文件关联打开。若没有出现窗口，可在浏览器中直接打开 `app\MoonKara.html`。
3. 点播放静音预览《星の帰り道》，或导入自己的歌词和音视频。`examples` 包含纯文本、逐行和逐字三版日语歌词。可用“项目”打开 `examples\hoshi-duet.moonkara.json` 体验振假名与和声双轨。示例不含录音。
4. 退出前从“项目”[导出项目文件](session.md)，并另外保存原始媒体。浏览器草稿与浏览器配置及工作台路径有关，移动文件夹、换浏览器或升级后可能无法自动恢复。

便携版使用系统自带的 .NET Framework 4.x 和本机浏览器，无需安装 MoonBit、Node.js 或启动服务器。可选的声学模型、人声分离权重和 FFmpeg 需[另外准备](../README.md)。命令行位于 `cli` 目录。可在解压后的目录中试用以下命令。

```powershell
.\cli\MoonKara.exe --lang ja check .\examples\hoshi.kara.lrc
.\cli\MoonKara.exe convert .\examples\hoshi.kara.lrc hoshi.ass
```

## 视频交付

打开新版便携包的 MoonKara Export.exe。选择工作台导出的项目、原唱视频或 WAV，按需添加伴奏、独立和声、字幕字体目录。没有配置 PATH 时，直接选择本机的 ffmpeg.exe。参见[导出与质检](production.md)。

便携包附带的 examples/ramune 目录包含双行演示项目、MP3 及声库署名。先从“项目”打开项目，再载入 MP3。此示例无需安装模型。

## 从源码打包

在[开发环境](../README.md#开发与测试)中使用 64 位 PowerShell 7。需要安装 Visual Studio Build Tools 的 MSBuild 和 Roslyn 组件。打包脚本从本机的 MoonBit SDK 读取许可声明，优先使用项目的 `.tools\moonbit`。请在仓库根目录运行以下命令。

```powershell
.\dev.ps1 -Build
.\package-windows.ps1
```

输出为 `dist\MoonKara-Windows-x64\` 和 `dist\MoonKara-Windows-x64.zip`。脚本使用已有的 `dist\MoonKara.html` 和 `dist\MoonKara.exe`，按固定清单收集文件，并将第三方声明写入 `THIRD-PARTY.txt`。可选词典和推理运行时是否可用取决于构建时的 HTML。重复打包会替换同名产物。

打包时会静默检查启动器能否定位工作台，运行日语歌词检查，并逐个核对 ZIP 内容与展开文件的 SHA-256。相同输入和工具链下，归档顺序和时间戳固定。输出的 SHA-256 可用于核对复制的包。脚本不会下载依赖，也不会对可执行文件签名。
