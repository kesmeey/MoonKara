# ラムネの月

[![《ラムネの月》片头，海边、玻璃汽水瓶和月亮](cover.jpg)](https://github.com/kesmeey/MoonKara/releases/tag/demo-ramune-v1)

海边的坡道上，两个人透过汽水瓶看见了两个月亮。副歌用「からん　からん」唱出玻璃珠在瓶里碰响的声音。

这首日语演示曲长 50 秒，D 大调，4/4 拍，每分钟 100 拍。主唱在 4.8 秒进入，24 秒起加入和声。视频为 1920 × 1080、30 帧/秒。

## 选择素材

| 想做什么 | 使用的文件 |
| --- | --- |
| 直接观看或跟唱 | [歌声版 MP4](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune.mp4) · [伴奏版 MP4](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune-karaoke.mp4)，均已烧录歌词 |
| 离线演示 | [完整演示包](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/MoonKara-Ramune.zip)（约 262 MB），含可直接打开的工作台、三版视频和音频素材 |
| 编辑时间轴 | [项目文件](ramune.moonkara.json) 搭配 [MP3](ramune.mp3) 或 [保留歌声、未烧录歌词的 MP4](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune-editor.mp4) |
| 查看歌词与字幕 | [日语原文](ramune.txt) · [逐字 LRC](ramune.kara.lrc) · [MoonKara 导出的 ASS](ramune-lyrics.ass) |
| 试听分轨 | [混音](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune.wav) · [伴奏](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune-instrumental.wav) · [主唱与和声](https://github.com/kesmeey/MoonKara/releases/download/demo-ramune-v1/ramune-vocals.wav)，均为 48 kHz、24 位立体声 WAV |
| 查看编曲 | [主旋律与和声 MIDI](ramune.mid) · [伴奏 MIDI](ramune-band.mid) · [主旋律 MusicXML](ramune.musicxml) · [和声 MusicXML](ramune-harmony.musicxml) |

## 在工作台里试一遍

使用当前源码构建的工作台时，也可以打开[双行版演示项目](ramune-stage.moonkara.json)，载入同一份 MP3 或编辑用视频。在 2.8 秒处看倒计时，在 27 秒处看双行交替、双描边、三色渐变与双注音。在“改音与锁定”中查看第五行的时间锁和「夏」的逐处注音。原演示包的工作台发布较早，使用原版项目即可。

1. 解压完整演示包，用 Edge 或 Chrome 打开 `MoonKara.html`。如果已有正在编辑的项目，请先导出备份。
2. 点“项目” → “打开项目”，选择 `ramune.moonkara.json`。项目保存了 8 行歌词、逐字时间、字幕样式和读音词典。载入后会切换为日语，可在顶部切回中文。
3. 点左侧的音视频导入按钮，选择 `ramune-editor.mp4`。这个版本保留了片头和片尾，可以在画面上直接叠加自己的字幕。使用源码构建的[工作台](../../README.md#打开离线工作台)时，也可以选本目录的 `ramune.mp3`。
4. 跳到 24 秒，选中「からん　からん　夏が鳴る」，打开单行循环。第二个「か」在 25.200 秒开始，试着在波形上拖动它的左边界，试听后点撤销。
5. 在“样式”中切换振假名或调整渐变终色，播放对比效果。要保留修改，分别导出项目和 ASS。

![在 MoonKara 中编辑副歌，预览区显示振假名和渐变扫光，波形上显示歌词打点](MoonKara.png)

## 复现字幕

在仓库根目录[构建命令行工具](../../README.md#打开离线工作台)后运行以下命令。第一次运行请确保输出文件名可用。

```powershell
.\dist\MoonKara.exe check examples/ramune/ramune.kara.lrc
.\dist\MoonKara.exe render examples/ramune/ramune.moonkara.json _build/ramune.ass
```

导出的字幕应与 [ramune-lyrics.ass](ramune-lyrics.ass) 一致。时间点按原创乐谱标记。一个汉字对应多个音符时会合并为一个扫光单元，因此本例适合检查编辑、预览和导出效果。要体验自动对齐，可另开项目，载入 [纯文本歌词](ramune.txt) 和 [音频](ramune.mp3)，按[整曲对齐说明](../../docs/plain.md)操作。

## 素材来源

歌词、旋律、伴奏和海边动画均为本次演示创作。使用 Sinsy 合成日语主唱与和声，并调整音高、音量和混响。歌声使用的 NIT SONG070 F001 由 HTS Working Group 发布，© 2004–2015 Nagoya Institute of Technology, Department of Computer Science。请在使用含歌声的素材时保留[完整署名](CREDITS.txt)及 [CC BY 3.0 许可链接](https://creativecommons.org/licenses/by/3.0/)。[声库随附声明](NIT-SONG070-F001-COPYING.txt)一并保留在此目录中。

伴奏版视频与伴奏 WAV 均不含合成歌声。本示例没有打包声库模型或字体文件。
