# 日语歌声对齐

## 安装和使用

本页介绍逐行 LRC 对齐。只有纯文本时请参阅[整曲对齐与多首录音评测](plain.md)，两种模式共用以下模型。

在 Windows 的项目根目录运行以下命令。需要 PowerShell 7、Node.js 22、curl、MoonBit 和原生编译工具链。首次转换需要约 3 GB 的临时磁盘空间，建议预留至少 4 GB 可用内存。

```powershell
.\setup-singing.ps1
.\dev.ps1 -Build
Start-Process .\dist\MoonKara.html
```

1. 用桌面 Chrome 导入逐行 LRC 和对应的 16 位 PCM WAV。每个行首时间要稍早于或等于第一个音。超过 12 秒的长句请先拆行。
2. 若有伴奏，可以先做[人声分离](separation.md)，点“使用人声校准”。清唱可直接进入下一步。
3. 点“日语声学对齐”，选择 `models/nextfire-ja.onnx`，先试一行。工作台通过文件大小和 SHA-256 验证模型，模型加载后会显示 NextFire。
4. 未知读音可在样式面板的[词典](dictionary.md)中补正。已标注的行不会被覆盖。用[单行循环和波形](timeline.md)复听，必要时拖动分界线。
5. 对齐结束后导出 LRC 保存。运行中关闭对话框会取消整批修改，完成后可整体撤销。浏览器内存不足时可先释放模型或缩短音频。

## 模型和许可

[NextFire 发布的日语罗马音歌声对齐模型](https://huggingface.co/NextFire/mms-300m-ForcedAligner-karaoke-ja-Latn/tree/2ab2b5f46539ee284703c281f286b01d2410ee12)使用 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)，仅限非商业使用。转换版本按同一许可处理，保留作者、模型来源和修改说明。仓库、HTML 和 EXE 均未包含该权重。

[安装脚本](../setup-singing.ps1)下载约 1.26 GB 的固定版本 safetensors 权重，按块缓存，失败后再次执行可续传。校验源文件后，[本地打包工具](../tools/pack-singing.mjs)把 24 层 Wav2Vec2 网络转换为 ONNX，线性层使用按输出通道量化的 int8 权重与动态 uint8 激活，卷积和归一化保留 float32。生成约 355 MB 的文件后再次校验。无需 Python。更换模型版本或调整量化策略时需要重新验证结构、词表、精度及哈希。

[MoonBit 对齐代码](../acoustic.mbt)将读音转换成罗马字并保留每个显示单元的起始字母位置。词分隔符和 CTC 空白均可充当间隔。音频按行重采样到 16 kHz，模型各帧相距 20 毫秒。Viterbi 搜索后，若获得至少一个最高分非空白帧的目标字母少于三分之一，该行保留原状。这个筛选规则不能识别所有错词和伴奏干扰。长音、特殊唱法及多音词仍需复核。

## 用自己的录音评测

准备一份人工校准的、使用 MoonKara 导出格式的增强型 LRC。每行应有行首、每个单元起点和行尾标签，时间精度为毫秒，单元划分要与当前词典一致。下例展示格式。

```lrc
[00:00.000]<00:00.350>星<00:00.710>の<00:01.030>帰り道<00:01.780>
```

在本机安装可选的浏览器测试依赖，编译完整工作台后，用同一份参考时间和 WAV 运行两次。第二次需要先安装分离模型。

```powershell
npm.cmd install --prefix .tools/browser-test --ignore-scripts --no-audit --no-fund playwright-core@1.55.0
.\dev.ps1 -Build
node studio/evaluate.mjs reference.kara.lrc song.wav
node studio/evaluate.mjs reference.kara.lrc song.wav --split
```

[评测脚本](../studio/evaluate.mjs)在离线 Chrome 中打开 `_build/MoonKara.html`，仅保留参考歌词中的行首时间和文字作为输入。它先验证所有行都完成、文字与分段一致，再统计各单元起点的平均绝对误差、中位数、最大值和 100 毫秒以内的数量。漏行或分段不匹配会报错，避免只统计成功片段。加 `--speech` 可改用 Kaiwa 朗读模型。测试不会改写输入文件。使用模型自己的输出作为参考只能检查回归，评估准确度应使用独立标注。

## 一次本机对照

从[高道慎之介等人的 JSUT-song](https://sites.google.com/site/shinnosuketakamichi/publication/jsut-song)取 `child_song/wav/003.wav` 前 15.3 秒，按 `todai_child/003.lab` 提供的音素时长取每个假名的首音起点。三个分析窗口从 0、5.7、10.3 秒开始。清唱使用 16 kHz 单声道。另将同段清唱混入合成和弦、低音和鼓声，得到 44.1 kHz 双声道测试输入。两次混音实验使用完全相同的文件和参考时间。

| 输入 | 平均绝对误差 | 绝对误差中位数 | 最大绝对误差 | 误差 ≤ 100 毫秒 |
| --- | ---: | ---: | ---: | ---: |
| 清唱 | 48.9 ms | 42 ms | 182 ms | 34/39 |
| 直接用混音 | 70.3 ms | 62 ms | 222 ms | 29/39 |
| 混音先分离人声 | 50.7 ms | 38 ms | 222 ms | 35/39 |

这里只测了一个歌手的一段清唱和人工混音，无法据此判断完整歌曲、合唱或真实录音棚混音的表现。分离后仍有起点偏差超过 200 毫秒。语料、参考时间文件和实验混音仅用于本机测试，不随仓库分发。
