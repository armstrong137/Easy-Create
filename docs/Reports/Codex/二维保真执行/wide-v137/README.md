# V137 独立阅读全景回程

基线 8086be3b。第 30 章改名夜航，进入第三节返回后点全景。screen.png 从左到右、从上到下展示 430×839 两倍密度界面，screen.mp4 按 32 毫秒间隔编码，解码 11 帧。原 zoom 序列为单独绘制，新增 screen 从应用最外层重绘边界捕获，保留底纸、操作按钮和实际镜头。11 帧哈希互异，缩放进度单调，停稳后全景为 1，返回章节仍为夜航。主干分叉露出，章框右下侧仍遮挡部分金纹，第 5 至 6 张根盘经过底部按钮，停稳后分离。需继续检查跨视口过渡。

运行 flutter test --no-pub -r expanded --timeout 10m --dart-define=WIDE_CHAPTERS=true --dart-define=EXPORT_FRAMES=true tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_growth_test.dart。临时副本仅改输出目录至 build/qa/wide-app137。5 项通过，静态分析无问题。151 张 age 与 V135 的 PNG 哈希全部相同，11 张 zoom 均变化。

独立工程 build/qa/fidelity-execution-baseline/wide-rest-review/project 同步 shaders/fidelity_canopy.frag 和 lib/presentation/outline/tree_scene/illustrated_art_asset.dart，实际入口 lib/main.dart 与 tools/tree_scene/fidelity_review_app.dart 哈希一致。flutter build apk --release --no-pub 后复制到上级 G1-wide-v137.apk。tools/tree_scene/scripts/verify-wide-review.ps1 通过，见 package137.json。构建有 Kotlin 插件迁移提示。APK 只供独立复验，未安装到设备。严格画质沿用 V134 的 19/25，G1、A2 未通过。
