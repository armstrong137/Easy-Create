# 生长书与阅读复用九处展叶

独立复验加载 BookGrowth 时持有冠层图集、木枝与着色器。两种视图共用 drawBody，生长时风角为零。手工构造且未传冠层的旧测试仍是对照。按以下顺序复跑，Android 构建在 build/qa/fidelity-execution-baseline/wide-rest-review/project 内运行 flutter build apk --release --no-pub。

    ./tools/tree_scene/scripts/stage-fidelity-live-outline.ps1 -WideChapters
    ./tools/tree_scene/scripts/stage-live-canopy.ps1
    flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true --dart-define=WOOD_FILM=true --dart-define=WIDE_CHAPTERS=true tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_live_preview_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_live_outline_test.dart tools/tree_scene/fidelity_review_gestures_test.dart

body-switch.json 为帧号、生长与阅读的同坐标树体差异像素数、生长与关闭冠层着色器的差异像素数。均含地影，未含镜头和枝牌。port-track.json 为帧号、席位、横纵坐标、中心 alpha 及 9×9 区域内 alpha 至少 200 的像素数。

首版 80% 树干过窄，直接提前全树展宽时，原有叶梢风动压力测试在 240 帧出现 3 个孤立缺口，故只在原稿 y=765 到 911 逐步引入主干提前展宽。

![原版](before.png)
![调整后](early-read-8.png)
![九成](early-read-9.png)
![生长书](book-growth.png)

[独立树体无风短片](wood.mp4) 取 210 到 300 帧，未含枝牌。5 项测试通过，17 组树体零差，1047 个挂点样本中心最低 247，覆盖至少 73。fold.json 原叶梢压力复验孤立缺口为零，未覆盖所有带无叶木枝的风动情况。八成时上章框旁仍有窄纹、后方旧干仍可见。G1、A2 未过。

复验包位于 build/qa/fidelity-execution-baseline/wide-rest-review/G1-wide-v43.apk。应用标识 com.easycreate.fidelity_live，和先前阅读复验包相同。仅内存示例数据，重启重置。APK v2 签名通过，32 个资源逐一比对成功，编译着色器 40592 字节。package.json 为最终包，before-package.json 为展宽前中间包记录。Android 和 iPhone 真机待测。
