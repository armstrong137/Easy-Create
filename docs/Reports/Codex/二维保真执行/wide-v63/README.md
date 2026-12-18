# V63 双章阅读托枝间距

[430 宽旧构图](before.png) · [430 宽新构图](support-430-10.png) · [360 宽](support-360-10.png) · [参考和实际四牌镜头](reference-review.png)

第九、十章静态对照也绘制了实际接枝。下章框在手机上的接点与母枝挂点水平重合。地线调整后第十章两点纵向距离约 450 逻辑像素，独立托枝大部分被主干遮盖。保留实框宽、字号、纸窗、原倍率和地线，按一个章标题字宽预留横向距离。这是本版构图试值。宽屏扣除已有间距，树龄 .9 至 1 渐入。

## 复验

- 使用 V62 高清工程资源。运行 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true --dart-define=LIVE_CROWN=true -r expanded，测试文件为 tools/tree_scene 下 fidelity_visible_support、fidelity_review_app、fidelity_twigs、fidelity_wide_chapters、fidelity_wide_rest、fidelity_live_outline、fidelity_late、fidelity_live_preview 各加 _test.dart。8 项通过。修改的两个 Dart 文件静态分析通过。
- 首先在旧版 360 宽第二章复现水平间距为零。新版本在 360、430、900 宽抽测第 2、5、10 章，分别为 28、28、117.5 逻辑像素。1566 个镜头采样无框体越界，纸窗中心命中，168 次翻章原点连续。66 条托枝抽测都有像素贡献。
- 430 宽第十章下章独立托枝可见像素由 492 增到 516，下节由 441 增到 468。第五章下章由 249 减至 244。像素数不能代表接枝自然程度。第十章根颈初版被金纹压住，母稿 x=588 红色最大正差 162。下节接头及渐隐位置跟随树皮后降至 27，x=610 为 192，保留原判据。下章仍偏靠近根部，右下节露出的金纹较短，整体构图离批准参考仍有差距。
- report.json 记录原位与同源重建。对本次实绘重新执行 compare-fidelity-png.mjs，三种宽度、三倍密度、带底和透明近景共六项补绘开关比较均未通过，最大误差 27 至 30，内部 P99 为 16 至 17。未改颜色或验收阈值。
- 独立包核查见 check63.json。正式页未切换。G1、A2 未通过，Android 和 iPhone 待测。
