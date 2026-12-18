# V98 成熟阅读木肩与留白

![左批准参考、中计划宽度、右窄框试绘](board.png)

V97 改动叶缘后，木肩仍占据两侧大部分背景。本次按原稿 (320,365) 至 (704,1005) 取样，以内置 image_gen 生成透明木干及上段接片。原 PNG、输入和提示词均登记在 fidelity_v1，哈希已复核。首试 first.png 的顶部出现水平淡边，弃用。当前用 365 至 403 行交接上下木体，在 930 行附近逐渐交还原根颈，另用原有左右疏枝。仅在隔离测试的成熟近景使用。它重画了原母枝，不能直接用于全景、冠层章节、年龄切换或正式应用。

每侧按母稿 160×460 像素取样，起点 (260,440)、(640,440)。alpha 小于 128 的像素分别从 20690 增至 64198、19179 增至 70163。space.json 比较裸母稿和接片合绘，不含文字和枝牌。10 个章节中心 alpha 均至少 240。四视口布局记录与 V97 相同。两张木干每单位 2.529、2.828 源像素，覆盖 430 宽 DPR3 的 2.371 需求，900 宽 DPR3 需要 4.963，两张图均不足。此结论仅限木干，未覆盖根盘。

左侧上章背后另有细枝，框底托枝偏细，右侧留白偏多。上段接缝处轮廓仍有局部残影，根颈与木干颗粒、亮纹未对齐。下一步优先对照木体边缘和金纹配准，再以同源分区补足最大采样密度，复查从阅读到全景的结构连续性。独立试绘不能替代原位与整体验收。

保留 V93 资源与 V94 疏冠导出目录，以下三次实绘及测试文件静态分析通过。前两组 board.png 与 V97 对应文件 SHA256 一致。正式入口与 APK 未更新，G1、A2 未过，双端待测。

    flutter test --no-pub tools/tree_scene/fidelity_composition_test.dart
    flutter test --no-pub --dart-define=FRINGE_STUDY=true tools/tree_scene/fidelity_composition_test.dart
    flutter test --no-pub --dart-define=OPEN_TRUNK_STUDY=true tools/tree_scene/fidelity_composition_test.dart
