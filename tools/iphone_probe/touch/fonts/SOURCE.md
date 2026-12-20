# 章牌宋体

两份字体均来自同一版本的 Noto Serif SC。使用 fontTools 4.69.1 抽取字形后，将 wght 固定为 600，输出静态 TrueType 轮廓。默认编号用小子集；改名出现子集外汉字时，可加载中文扩展字库。

| 文件 | 字体家族 / PostScript 名称 | 覆盖 | 字节 |
| --- | --- | --- | ---: |
| chapter.ttf | Easy Create Chapter / EasyCreateChapter-Semibold | 169 个码位，含默认书名、章节目字、中文数字、ASCII 数字与标点、中文标点 | 54,072 |
| chapter-han.ttf | Easy Create Chapter Han / EasyCreateChapterHan-Semibold | GB2312 一级汉字 3,755 个、二级汉字 3,008 个，共 6,763 个，含“山河”“云端”“春雨”“旧梦” | 2,919,436 |

扩展字库的字符表通过 Python 标准库 gb2312 解码生成，遍历首字节 B0–F7、尾字节 A1–FE，跳过未分配位置。生成后逐字核对输出 cmap 与全部 6,763 个码位完全一致。中文标点和数字由首选小子集提供。按应用字库说明移除 52 个 ASCII 字母映射，英文使用项目原来的 Cormorant Garamond 半粗斜体。扩展字库之外的姓名、生僻字可继续沿用应用的后续字体回退。

原始字体取自 [Google Fonts 官方仓库的固定提交](https://github.com/google/fonts/blob/8b0a1d0f5983c89bc2b93f1b5fb55f9e252744b5/ofl/notoserifsc/NotoSerifSC%5Bwght%5D.ttf)。两份衍生字体均使用独立家族名，并保留上游版权及许可记录。随包分发时须包含 [SIL Open Font License 1.1 及版权声明](OFL.txt)。

| 文件 | SHA-256 |
| --- | --- |
| 上游可变 TTF | 050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9 |
| chapter.ttf | 85999912a6b035913bcb045f51760f3ceb23f4f308f53cb77dbc092d662518cf |
| chapter-han.ttf | 163a625fb0b70fa3a620ef7439bb399cd198ff1a7e5b1f5250ab5474e9a2291d |
