# EasyCreateChapter 正式字体

`EasyCreateChapter-Semibold.ttf` 来自 Noto Serif SC。采用与枝桠牌相同的 600 字重，包含 30,666 个 Unicode 码位。字体家族为 `EasyCreateChapter`，PostScript 名为 `EasyCreateChapterFull-Semibold`，可与试稿字体同时注册。

母字体取自 [Google Fonts 官方仓库固定版本](https://github.com/google/fonts/blob/8b0a1d0f5983c89bc2b93f1b5fb55f9e252744b5/ofl/notoserifsc/NotoSerifSC%5Bwght%5D.ttf)。本次构建使用该版本的本地缓存。版权归 Google Inc.，随字体分发时保留[完整 OFL 1.1 授权及版权声明](EasyCreateChapter-OFL.txt)。

| 文件 | 大小（字节） | SHA-256 |
| --- | ---: | --- |
| 上游 NotoSerifSC[wght].ttf | 25,125,512 | 050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9 |
| EasyCreateChapter-Semibold.ttf | 14,853,900 | a591f1b418f2b6343295144c024e49eb10458df928a132c9794fc01d04448866 |
| EasyCreateChapter-Boot.ttf | 26,856 | 8791c08869aedaecbb2d9ccef8fccfc1a0918763b8f4cad2a55a5d95c2c85c6f |
| CormorantGaramond-SemiBoldItalic.ttf | 646,744 | 377500c83f0f9081a0b543f80266323c718c808387f7913d3476ff71da299072 |

## 中英文分工与复现

中文、纯数字和标点沿用章牌的正体。纯西文内容按原版使用 `EasyCreateBrand` 的 600 斜体。混排和编辑框优先使用宋体，将英文交给同一份 Cormorant Garamond。为了防止宋体本身的拉丁字形抢先命中，生成时仅从字符映射中移除英文原字库已覆盖的 262 个拉丁字母。中文不会被整体倾斜。符号、字形表、竖排度量和变体选择符保留，生僻字和表情继续依赖平台后备字体。

Web 启动提示使用 26,856 字节的宋体子集。Flutter Web 的 CanvasKit 在清单没有 `Roboto` 家族时会自动联网下载 Roboto。此处只用这个注册名指向同一宋体启动子集。正文的默认家族为 `EasyCreateChapter`。在本地 HTTP 站点运行 `node tools/iphone_probe/check_app_font.mjs http://127.0.0.1:18947/`，测试会阻止外部请求，核对启动标题、提示文字和新建对话框所用字体。

用 Python 3.14、fontTools 4.69.1，在含上游原文件和旧英文文件的独立目录中运行。中间文件只供复现，应用不打包它。

```python
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools import subset
from unicodedata import name

font = TTFont("NotoSerifSC[wght].ttf", recalcTimestamp=False)
font = instantiateVariableFont(font, {"wght": 600}, inplace=True)
names = font["name"]
for key in (1, 2, 3, 4, 6, 16, 17, 25):
    names.removeNames(nameID=key)
for key, value in {
    1: "EasyCreateChapter", 2: "Semibold",
    3: "1.000;EasyCreate;EasyCreateChapter-Semibold",
    4: "EasyCreateChapter Semibold", 6: "EasyCreateChapterFull-Semibold",
    16: "EasyCreateChapter", 17: "Semibold",
}.items():
    names.setName(value, key, 3, 1, 0x409)
font.recalcTimestamp = False
font.save("song-master.ttf")
font = TTFont("song-master.ttf", recalcTimestamp=False)
brand = TTFont("CormorantGaramond-SemiBoldItalic.ttf")
latin = {u for u in brand.getBestCmap() if name(chr(u), "").startswith("LATIN ") and chr(u).isalpha()}
for t in font["cmap"].tables:
    if t.isUnicode():
        for u in latin:
            t.cmap.pop(u, None)
font.save("EasyCreateChapter-Semibold.ttf")

boot = TTFont("song-master.ttf", recalcTimestamp=False)
sub = subset.Subsetter()
sub.populate(text="正在点亮你的宇宙…" + "".join(chr(c) for c in range(32,127)))
sub.subset(boot)
for k, v in {1: "EasyCreateChapterBoot", 3: "1.000;EasyCreate;EasyCreateChapterBoot-Semibold",
             4: "EasyCreateChapterBoot Semibold", 6: "EasyCreateChapterBoot-Semibold"}.items():
    boot["name"].removeNames(nameID=k)
    boot["name"].setName(v, k, 3, 1, 0x409)
boot.save("EasyCreateChapter-Boot.ttf")
```

核验了试稿小字库保留的 169 个码位和扩展字库的 6,763 个汉字。所有对应字形的轮廓、水平与垂直度量一致。英文文件与变更前相同，随包保留[原许可](CormorantGaramond-OFL.txt)。
