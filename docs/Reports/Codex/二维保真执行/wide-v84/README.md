# 第十章连续改变视口

[实绘](board84.png) 从左到右是 360×800、430×839、900×1280，按同高缩略。左右章、节牌仍在画内。平板上节牌承托与背景木纹接近，下章金色枝末端与树身有明显色界，整体视觉继续待验。

在 V83 复验工程资源就绪时执行

    flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=TREE_FIDELITY_EXPORTED_CANDIDATE=true --dart-define=TREE_FIDELITY_CAPTURE_CONTROLS=true tools/tree_scene/fidelity_review_app_test.dart

同一示例书从 430 切到 360、900 后返回 430。DPR3 采集，五个按钮矩形均在屏内且互不重叠。母稿和分层在模式按钮外逐像素一致，高清回切全屏一致。排除左上按钮后，按图示顺序高清相对母稿变化 661048、861257、4198918 像素，最大通道差 19、19、17。未改变渲染或重打包。V83 六项高清开关严格差异仍未解决。
