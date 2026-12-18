# V97 下节托枝与疏冠合绘

![批准参考、计划宽度、窄框试绘](board.png)

第九、十章，430×839 DPR3。board.png 两列候选都用 V94 的独立疏冠，original-crown.png 使用原冠。两组各运行 360×800、430×839、430×932、900×1280。rows.json 与 V96 布局记录 SHA256 一致。章框 108 仍是右列独立试绘，正式入口与 APK 未切换。

[同一疏冠窄框接头修正前](before.png) · [修正后](joint.png)

画面取 (720,1510) 起 570×580 物理像素。第十章挂点 (456,558)，下节接点约 (642.6,1125)。此前末段向下，与框木形成折角。双章下节的右下行枝在接框前转为右上，余梢沿切线延伸。固定两端，接近水平或竖直时逐步恢复原截面。三组实际跨度核对末段方向及端点，99 个方向抽样检查网格正面积。

首试根颈红色峰值增量 75，延迟转弯后增至 116。保留原根颈与框侧阈值，将双章下节的前景遮罩中心向框内移动半径的 35%，避免把亮纹叠在母干上。四文件静态分析、39 项回归及独立疏冠试绘通过。接合折角改善，主干两侧粗枝及上部冠层仍挤占留白，框侧木纹清晰度与母干不统一。尚未证明所有树龄及镜头中连接自然。G1、A2 未过，双端待测。

沿用 V93 复验工程，先按 V94 导出独立疏冠，再复跑

    flutter test --no-pub tools/tree_scene/fidelity_composition_test.dart tools/tree_scene/fidelity_twigs_test.dart tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_wide_rest_test.dart
    flutter test --no-pub --dart-define=FRINGE_STUDY=true tools/tree_scene/fidelity_composition_test.dart
