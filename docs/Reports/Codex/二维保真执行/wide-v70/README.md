# V70 托枝缩小采样

[本版实绘](wood-review.png) 与 [V69](../wide-v69/wood-review.png) 对照。第一行右半图内部 107 个绿色通道值变化，第二行右侧长枝未变。430×932 DPR3 第十章的下节从 (456,558) 接至 (602.7,1135.3)，倍率 2.3713，投影约 1413 像素，仍用原图。锐度和色温不协调仍在。下一步在这个实际投影下，把托枝末段与母干分别同倍率实绘，按局部网格的轴向与横向压缩程度检查采样，另对照原图木纹和母干的色差。

短枝从 (25,70) 到 (244,171)，以相同网格原图八倍实绘，逐格取 64 点均值。比较两边 alpha 均至少 248 的 RGB 平均绝对差。旧版 2280 点 17.34，仅切换 medium 为 16.94，独立加载时逐次减半、按完整投影选择至少 1.2 倍宽度的预滤波层后 2280 点 5.66。门限 6 仅用于该局部反走样回归。三层随复验页释放，连续变焦切层的可见性及真机开销待测。

在 V69 素材工程更新入口 main.dart 和两个绘制文件，核对哈希后重建，包核验见 check70.json。第一次增量构建漏更新 main.dart，已隔离，不使用。完整复跑先执行 ./tools/tree_scene/scripts/stage-fidelity-live-outline.ps1 -WideChapters。flutter test --no-pub --dart-define=WIDE_CHAPTERS=true 传入 tools/tree_scene 下 fidelity_twigs_test.dart、fidelity_visible_support_test.dart、fidelity_review_app_test.dart、fidelity_live_outline_test.dart 四项通过。六个修改文件静态分析通过。./tools/tree_scene/scripts/audit-wide-rest.ps1 实绘通过，严格比较仍为 13/19，六项近景补绘开关比较失败，最大 17–18，内部 P99 11–14。正式入口未变，G1、A2 未过，双端真机待测。
