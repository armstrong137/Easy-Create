# V95 根盘展宽与整树复验

基线 9acfda07。review95.png 首排为批准正视、基线生长第 0、52、63、105 帧。第二排为 116、120、121、126、135。末排为成熟、批准承托和复验冠层章节缩放 0、5、10。正视整体形状接近，底色和接地影较平。中龄至成熟旧枝与新叶拥挤。冠层章节的牌被冠层围绕，批准图在低位粗干处，不能用不同章节直接判定同机位达标。应补同章低位构图对照。未采用 V94 独立疏冠。

roots95.png 每两行上旧下新，左右分别为第 117、123 帧，第 129、135 帧，第 141、150 帧。每帧截取 (124,990) 起 840×420。旧版冠枝延迟也用于根缘，导致主干先增粗而两侧根纹挤窄。现按原稿高度 1150 到 1325 平滑消除这一延迟，保留纵向落地和根颈以上动作。树龄 .82 的半分辨率透明轮廓跨度原为 197，新增大于 200 的回归先失败后通过。实绘第 123 帧两侧仍有细密竖纹，需核对根趾分区和遮挡，整体未通过。

在原复验工程资源上运行以下命令。采集前保存 build/qa/wide-app/film 以便前后对照。

    flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=EXPORT_FRAMES=true --dart-define=TREE_FIDELITY_EXPORTED_CANDIDATE=true --dart-define=TREE_FIDELITY_CAPTURE_CONTROLS=true tools/tree_scene/fidelity_review_app_test.dart
    flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true --dart-define=WIDE_CHAPTERS=true tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_live_preview_test.dart tools/tree_scene/fidelity_live_outline_test.dart tools/tree_scene/fidelity_review_gestures_test.dart

compare95.json 的 sha 和 after 是两版 PNG SHA256。changed 是旧版相邻帧绿色通道差超过 20 的像素数，不能当作版本差异。逐像素版本差异只在第 106 至 149 帧，纵坐标 1130 至 1419。11 帧缩放无变化。root95.json、root95b.json 分别记录旧版和新版。1088×1446 画面取 y=1280 至 1325、绿色通道低于 140 的最外两点。跨度首次超过 397 由第 126 帧提前至 122 帧，第 123 帧由 397 增至 419，成熟均为 754。帧号除以 150 为树龄，并非设备时间。入口实绘和四项回归通过。静态分析仍有测试原有五条花括号提示。未更新正式入口及 APK。
