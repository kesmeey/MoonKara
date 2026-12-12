# 在本机分离人声与伴奏

分离可以减弱伴奏对歌词校准的干扰。它会估算两条音轨，和声、混响或乐器声可能串入另一轨。先用一小段音频试听，再决定用哪条音轨校准。

## 首次安装

在项目目录打开 PowerShell 7。安装脚本会联网下载 ONNX Runtime Web 和两个分离模型，模型共约 75 MiB。已安装的文件会重新校验。脚本遇到校验失败会停止，保留原文件。

```powershell
.\setup-separation.ps1
.\dev.ps1 -Build
Start-Process .\dist\MoonKara.html
```

构建需要 MoonBit 和 Node.js。打开生成的 HTML 后可以断网使用。工作台只会读取你选中的本地文件，音频不会上传。此脚本只准备分离所需资源，日语自动对齐使用的模型需另行安装。

## 从混音到歌词校准

1. [载入音视频](media.md)。分离使用单声道或双声道 16 位 PCM WAV，采样率 8–96 kHz，解码后的文件上限 128 MiB。推荐使用 44.1 kHz 的原始混音。
2. 点击 **人声分离** 和 **选择两个模型**。进入 `models/spleeter`，按住 Ctrl 同时选中 `vocals.onnx` 和 `accompaniment.onnx`。文件顺序不限。工作台会再次核对 SHA-256。
3. 等待分离完成。关闭对话框可中止正在运行的任务，原音频保持不变。
4. 点击 **使用人声校准**，用人声波形检查歌词时间或运行声学对齐。再次打开对话框可切换到伴奏或原声。切换音轨不会改写歌词。
5. 如需保留结果，分别导出 `vocals.wav` 和 `accompaniment.wav`。临时音轨存放在内存中，更换音频、清除缓存或关闭页面前请先保存。

若按钮不可用，先检查是否载入 WAV，确认工作台已在安装运行时后重新构建。内存不足时请缩短音频。首次尝试建议使用桌面版 Chrome 或 Edge。

## 实现与验证

MoonBit 的 [separation 包](../separation/split.mbt) 将输入按 44.1 kHz 采样，用 4096 点 Hann 窗和 1024 点步长计算短时傅里叶变换。每块 512 帧，重叠区提供上下文，中间 480 帧用于输出。[后台 Worker](../separation/worker/main.mbt) 用 ONNX Runtime Web 在 CPU 上运行两次推理。模型输入参考 [sherpa-onnx 的 Spleeter 示例](https://github.com/k2-fsa/sherpa-onnx/blob/master/scripts/spleeter/separate_onnx.py)。

MoonBit 用两份模型输出计算软掩码，沿用原相位合成人声，模型范围外约 11 kHz 以上的频率留在伴奏中。其他采样率采用线性插值，可能损失细节。人声与伴奏保持原采样率、声道数和样本数，伴奏取原始 PCM 与量化人声之差，两轨逐样本相加等于原 PCM。导出只保留音频数据，不复制附加元数据。

运行 `moon test separation --target js` 可离线验证格式校验、立体声相位、跨块重采样和逐样本还原。测试使用固定掩码，无需下载模型。验证真实推理时，请加载有明确人声和乐器的片段，分别试听并检查歌词时间。

## 来源

[Deezer Spleeter](https://github.com/deezer/spleeter) 的代码采用 [MIT 许可证](https://github.com/deezer/spleeter/blob/master/LICENSE)。安装脚本下载 [csukuangfj 的 Spleeter 双轨 ONNX 转换版本](https://huggingface.co/csukuangfj/sherpa-onnx-spleeter-2stems/tree/7001ba316a615cacddb3f9ef3ec416661a277e26)，所选版本未附独立的权重许可证。仓库和工作台 HTML 均不包含模型权重。需要再分发权重时，请先向上游确认许可。
