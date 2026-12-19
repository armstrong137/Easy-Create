# V136 冠层章框与主干

三张图分别为 360×800、430×932、900×1280 的第 30 章桌面实绘，左侧 V135，右侧 V136。主干轴线 x=520 的屏幕坐标分别从 113.64、133.95、274.18 移至章框右边缘 180.04、213.20、417.10。纸窗位置和字号未变。主干上部可见，宽屏左侧金纹仍有部分遮挡，下节细枝与底色接近，仍需检查回到全景后的分叉和枝端。

在 fidelity_visible_support_test.dart 增加实绘矩阵断言，原版 360 宽第 11 章实测 175.65，小于 180.03。首版所有冠层章统一移树，430 宽第 20 章下节可见像素降至 324，被原检查拒绝。现以中央分叉页 y=392 至 584 中线为界，章框底端仍在分叉上方时保留原镜头。复用翻页接枝补偿，430 宽第 20 章下节可见 986 像素。pan、jump、support 分别为越界、翻页首帧偏移和托枝覆盖。

运行 flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_deep_reading_test.dart tools/tree_scene/fidelity_wide_crown_test.dart，5 项通过。两份修改的 Dart 文件静态分析通过。未重跑 V134 严格静态检查，未更新 APK 和正式入口。G1、A2 未过，双端待测。
