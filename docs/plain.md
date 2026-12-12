# 从纯文本生成整首歌的时间轴

## 在工作台中使用

1. 点“载入音视频”，打开与歌词对应的录音。处理混音时，可以先[分离人声](separation.md)并切换到人声轨。
2. 点“纯文本”，粘贴完整歌词，每行一句。保留每一次重复演唱，删掉歌名、演唱者、和弦和段落标记。也可直接导入 UTF-8 TXT，格式见[日语示例](../examples/hoshi.txt)。
3. 选择一种方式生成逐字时间。已有时间标签时，请使用逐行 LRC 模式保留人工调整。
4. 生成后单行循环复听，在[波形上拖动分界线](timeline.md)。一次撤销可以恢复生成前的歌词。导出 LRC 后仍可继续校对，导出[项目文件](session.md)还可以保存纯文本草稿、样式和自定义读音。

| 方式 | 适用情况 | 注意事项 |
| --- | --- | --- |
| 按音量估算 | 没有安装模型，或希望先试听草稿 | 根据音量分配大致时长。连续伴奏、拖音和不均匀的语速容易造成偏差。 |
| 对齐整首歌 | 有完整日语歌词和匹配的音源 | 先选本机 `models/nextfire-ja.onnx`，日语朗读可选 Kaiwa。见[安装和许可](singing.md)。 |

模型需要完整、按演唱顺序排列的文字。生僻词、特殊读法可在“样式”补充[读音](dictionary.md)。词典识别出的复合词会整体计时。推理中关闭窗口会中止任务。某一行缺读音、匹配过弱或推理失败时，不会用半成品替换原项目。

命令行也支持按音量生成草稿。下面两条命令依次提取音轨和估算时间，输入视频应与歌词相匹配。

```powershell
.\dev.ps1
.\dist\MoonKara.exe extract ".\星の帰り道.mp4" ".\星の帰り道.wav"
.\dist\MoonKara.exe align .\examples\hoshi.txt ".\星の帰り道.wav" .\draft.lrc
```

## 实现与限制

[MoonBit 代码](../plain.mbt)把音频分为约 10 秒的区块，在拼接处向两侧各取约 1 秒上下文。每个区块的模型输出仅保留对应核心区间，每帧间隔 20 毫秒。静音块保留其时间长度，只允许空白标签通过。对全曲做一次 [CTC 路径搜索](../align/ctc/align.mbt)，允许同一句歌词跨越多个区块。行首在首个单元之前最多预留 160 毫秒，行尾不越过下一行首个单元的起点。

声学模式单次最多处理 10 分钟音频。文本最多 65,536 个 UTF-16 码元。CTC 回溯表的上限是 134,217,728 个状态格，过长或过密的歌词会在推理前提示拆分。逐行 LRC 模式的每行 12 秒上限不适用于整曲模式。

## 无时间标签的实测

使用[高道慎之介等人的 JSUT-song](https://sites.google.com/site/shinnosuketakamichi/publication/jsut-song)及配套的 HTS 时长标注，按编号顺序取前 6 个有标注的完整录音。将辅音及其后元音合成一个假名单位，鼻音和促音单列，在换气或停顿处换行。参考起点取该单位的首个音素时间。模型只接收完整清唱录音和按演唱读音整理的假名行，去掉了所有时间标签。没有使用行首提示、伴奏分离或人工修正。

| 编号 | 行数 | 起点数 | 平均绝对误差 | 绝对误差中位数 | 最大绝对误差 | 误差 ≤ 100 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 003 | 6 | 78 | 42.36 ms | 35 ms | 162 ms | 72 |
| 004 | 8 | 71 | 74.45 ms | 52 ms | 317 ms | 53 |
| 007 | 8 | 60 | 65.17 ms | 69.5 ms | 137 ms | 47 |
| 010 | 12 | 87 | 95.40 ms | 67 ms | 882 ms | 64 |
| 012 | 18 | 213 | 60.23 ms | 52 ms | 442 ms | 187 |
| 014 | 13 | 149 | 54.05 ms | 37 ms | 658 ms | 127 |
| 总计 | 65 | 658 | 63.35 ms | — | 882 ms | 550 |

按起点数加权，83.6% 的起点落在参考时间前后 100 毫秒以内。测试使用同一名歌手的清唱和从标注还原的读音，不涵盖汉字读音推断、合唱或商业混音。个别词偏差接近一秒，请实际试听。该评测检查单元起点，不评估行尾持续时间。

## 在本机复测

从语料主页自行取得录音和带时长的标签，遵守其使用条款。将压缩包解到 `_build/songtest`，保留 `todai_child` 与 `jsut-song_ver1/child_song/wav` 子目录。录音和派生参考文件只留在本地。安装歌声模型后，在 PowerShell 7 中执行以下命令。

```powershell
npm.cmd install --prefix .tools/browser-test --ignore-scripts --no-audit --no-fund playwright-core@1.55.0
.\dev.ps1 -Build
$dir = '_build/songtest'
foreach ($id in '003','004','007','010','012','014') {
    node tools/jsut.mjs "$dir/todai_child/$id.lab" > "$dir/$id.kara.lrc"
    if ($LASTEXITCODE) { throw "Invalid label $id" }
    node studio/evaluate.mjs "$dir/$id.kara.lrc" "$dir/jsut-song_ver1/child_song/wav/$id.wav" --plain
    if ($LASTEXITCODE) { throw "Evaluation failed for $id" }
}
```

也可用自己的录音和经过人工校准的增强型 LRC。运行 `node studio/evaluate.mjs reference.kara.lrc song.wav --plain`。评测会校验每行分段完全一致，并检查撤销后是否恢复原歌词。
