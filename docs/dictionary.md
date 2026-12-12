# 日语扩展词典

工作台自带 139 个手写词条。安装扩展词典后，离线页面还能查询 121,415 个日语词形，包括「蜃気楼」「雨上がり」等复合词和「輝い」「出会っ」等活用形。这两个词表有重合，词形数量也不等同于歌曲的注音准确率。

## 在 Windows 上安装

在仓库根目录使用 PowerShell 7、Node.js 22 和系统自带的 `curl.exe`、`tar.exe` 运行以下命令。构建工作台还需要 MoonBit SDK。

```powershell
.\setup-dictionary.ps1
.\dev.ps1 -Build
```

首次运行会下载约 12 MB 的源包。脚本将源包和结果保存在已忽略的 `.tools/dictionary/` 下。再次执行会校验并复用缓存。若文件校验失败，先把报错中指出的文件移出缓存目录再重试，脚本不会覆盖它。

打开 `dist/MoonKara.html`，切换到平假名并输入「蜃気楼と眩しい恋人に出会った」，应读作「しんきろうとまぶしいこいびとにであった」。使用时无需联网，也无需安装 MeCab。未安装扩展词典或以 `node studio/build.mjs --lite` 打包时，手写词表和用户词典仍可用。

命令行执行 `.\dev.ps1` 时，如果本地词典已安装，脚本会在当前终端设置 `MOONKARA_LEXICON`。随后运行 `MoonKara.exe guide` 会加载同一份扩展词典。也可以将该环境变量指向另一份生成的 `reading.lex`。普通用户 TSV 仍作为最后一个命令行参数传入。

## 读音优先级

1. 用户词典优先，同一位置有多个用户词条时取最长的一个。可通过「样式」中的词典为专有名词或特殊唱法指定读音。每行写原文、制表符和假名。
2. 其余位置从手写词表和扩展词典里选最长的词形。长度相同时采用手写读音，例如「明日」默认读「あした」。
3. 仍未识别的汉字保留原文，供人工校对。系统按词形匹配，无法凭上下文消除所有歧义。若「明日」在某首歌里唱「あす」，可添加以下一行。

```tsv
明日	あす
```

## 数据来源和复现

[MeCab IPADIC 的 Debian 源码包](https://packages.debian.org/en/source/bullseye/mecab-ipadic)版本为 `2.7.0-20070801+main`。词典由奈良先端科学技术大学院大学（NAIST）发布，含源自 ICOT 的词条。分发派生词典时须一并保留[版权声明和许可全文](https://metadata.ftp-master.debian.org/changelogs/main/m/mecab-ipadic/mecab-ipadic_2.7.0-20070801%2Bmain-3_copyright)，包括 ICOT 的免责条款。工作台打包时会把 `COPYING` 与词典一起嵌入 HTML。

[安装脚本](../setup-dictionary.ps1)先校验[源压缩包](https://deb.debian.org/debian/pool/main/m/mecab-ipadic/mecab-ipadic_2.7.0-20070801+main.orig.tar.gz)的 SHA-256，再解压 CSV 和许可文件。它会再次校验生成的 `reading.lex`、`COPYING`，三个预期值都固定在脚本内。原始数据与生成文件均无需提交。

[转换脚本](../tools/dictionary/generate.mjs)按 EUC-JP 解码，取 CSV 第 12 列的读音，转为平假名。它选用普通名词、动词、形容词等表，跳过人名和地名专表、纯假名词、文语活用及单字动词和形容词。单字若有多个读音就跳过。多字词只在最低代价和次低代价相差至少 2,500 时选用最低代价的读音。这个阈值是筛选规则，不能保证该读音适合每首歌。

[MoonBit 读取器](../lyrics/reading/extended.mbt)通过 `@reading.install_lexicon(text)` 安装按 UTF-16 字典序排列的 UTF-8 词表，按首字建立行索引，并在对应范围二分查找。安装成功返回词形数。错误时保留原有索引，传入空串会卸载扩展词典。应用只需在初始化时调用一次，之后可继续使用 `@reading.analyze`。用户编辑的 TSV 由独立的 `@reading.dictionary` 解析，无需排序。
