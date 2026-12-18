# V114 冠层上节托枝

![第 21 章原倍率，左 V113，右 V114](panel114.png)

原先按上一章挂点是否存在来决定上节木轴是否增粗，冠层单章永远跳过。改按节牌席位选择截面。木心、原稿 UV、接框位置及出生时序沿用原逻辑。原有缩小层只按枝长选择，增粗后局部发糊。上节按最粗截面倍率上界 1 + 0.9 + 1 和短枝保宽计算采样需求，复用原图和已有缩小层。

![第 10 至 30 章，逐行从左到右](high114.png)

按 V113 同一操作在 430×839 DPR3 采集。第 21、23、29 章上节托枝更清楚，末端与框底仍有尖角，下节托枝偏细，冠顶留白仍大。下一步对照纸窗原图核实接点两侧余梢和冠缘叶簇，不改章牌尺寸。正式入口未切换，G1、A2 未通过，双端真机待测。

- 先复现同一托枝单章与双章轮廓首个差异像素 26109，另复现半分辨率误采样。六组出生进度与像素尺度验证轮廓，另检查枝长投影 521 像素时采样与原图一致。
- 第 21 章局部 x=[650,890)、y=[1230,1480) 的绿色通道小于 175 且四邻域也满足的点，四邻域拉普拉斯绝对值均值在旧版、仅增粗、最终版依次为 58.59、31.38、50.37。取样点集不同，高频变化也可能含混叠，仅辅助复查。见 metrics114.json。
- 三视口翻页零越界。430×932 第 20 章单独撤去上节托枝后差异超过 8 级的像素由 2229 增至 3780。独立工程同步 fidelity_twigs.dart 后增量构建 release，签名与资源见 package114.json。
- 运行 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true tools/tree_scene/fidelity_twigs_test.dart tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_wide_crown_test.dart tools/tree_scene/fidelity_wide_rest_test.dart tools/tree_scene/fidelity_review_app_test.dart 。五项通过，改动文件静态分析通过。
