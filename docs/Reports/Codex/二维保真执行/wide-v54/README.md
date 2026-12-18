# V54 节枝遮挡

[第十章原图](before54.png) / [调整后](support-430-10.png) / [第二章](support-430-2.png)。固定四牌布局与树体，逐次将一根独立托枝生长进度设零，比较最终 DPR1 画面任一 RGB 通道差大于 8 的像素数。包含框体的一体式短托仍在，计数只代表独立接枝可见贡献，不证明接头连续。

[旧数据](before54.json) / [新数据](support.json)。360、430、900 宽各查第 2、5、10 章。两节合计 18 条中有变化的从 6 增至 18，430 宽第十章由 0、0 增至 224、441。四席同时露出的试验造成主干竖直残枝，已放弃。当前仅在节框接点半径 44 逻辑像素内复绘当帧枝条，使用 srcATop 限制在树体覆盖内，树龄 .9 至 1 渐入。局部图层额外成本真机待测。节枝仍细，接点附近其他枝交叉时也可能显露。

上章独立托枝九窗均为零。drop 是下章框接点相对母枝的投影纵向偏移，430 宽第十章达 449.97 逻辑像素。下一步在保留地线、牌宽和命中的条件下检查高位接枝轴线与章框的遮挡，不将局部复绘直接套用到章框。

执行 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true -r expanded tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_wide_rest_test.dart tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_twigs_test.dart。5 项通过，静态分析通过。正式页与 V46 包未改。G1、A2 未过，双端真机待测。
