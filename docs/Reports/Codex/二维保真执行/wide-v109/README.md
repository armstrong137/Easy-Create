# V109 根趾高清补绘与地线复验

![左为 V108 根盘，中为 V109 根盘，右为 V109 全景](app109.png)

[精纹与六图根盘合成](core.png) · [原倍率左根趾、右根趾与右侧交接](joins.png)

从 mature-reference-cutout-v1 原尺寸直绘 (200,1085) 及 (636,1085) 起 248 方形作为参考，内置 image_gen 各补绘 1254 方形原图。素材清单记录 mature-open-lefttoe-v1 与 mature-open-righttoe-v1 及其提示词、透明度、哈希。每单位约 5.06 源像素。左侧细芽、右侧木节和碎石与原稿有差异，仍需整体审查。

扩大采样区至母稿 (190,908) 起 704×456 后，旧版在前根左边缘约 (418,1321) 检出地线下像素改变。同方式录制前后图仍能复现。根盘在渐变已归零的 974 至 1318 行边界硬裁后该检查通过，未补图时左根趾 (320,1250) 仍零变化。补图后按 900 宽三倍密度最大近景实绘 3495×2264，六处采样窗均有变化，alpha 全同，1320 行以下 RGBA 一致。

    flutter test --no-pub -r expanded --dart-define=OPEN_ROOT_STUDY=true tools/tree_scene/fidelity_composition_test.dart

独立安装包 build/qa/fidelity-execution-baseline/wide-rest-review/G1-wide-v109.apk 在 V108 工程上增量加入两页。左侧下滑至第 10 章，左上从高清点五次进入根盘。三视口进入根盘各读六页，沿用精纹三页。切到窄框后释放。九页 RGBA 共约 54 MiB，真机内存和帧率待测。桌面 40 项回归、独立根盘测试及三文件静态分析通过，APK v2 签名与 47 个文件核验见 package109.json。构建有插件 Kotlin 迁移提示。正式入口未切换，G1、A2 未过，双端真机待测。
