# V101 成熟双章木干复验应用

![左高清、中木干、右木干模式全景](app101.png)

桌面 Flutter 组件测试，430×839 逻辑像素，三倍密度采集。独立应用使用内存示例书，重启清空。安装包位于 build/qa/fidelity-execution-baseline/wide-rest-review/G1-wide-v101.apk，与旧复验包同标识，非正式页。启动在第 30 章，在左半屏向下逐章滑到第 10 章。左上从高清依次切母稿、分层、木干，再按一次恢复高清。木干仅在示例书双章近景启用，单章冠层保留原构图。下方全景切回完整树冠，可返回章节并轻点右下第三节进入编辑。生长书沿用原路径。

FidelityOpenTrunk 由对照测试和复验应用共用，引用当前阅读资产绘制树底，另持有四个透明图页，释放时与原阅读资源分别清理。保持原计划章框宽度。复用当前阅读底图后，V99 三联图差异集中于底部地影区域，接缝透明像素仍为 58、180。纸窗位置和原位全景在独立对照中继续验证。测试实点第十章第三节，核对卡片内容，返回木干并切回高清后逐像素还原。360、430、900 三档宽度均核对切换。静态分析与 39 项回归、OPEN_TRUNK_STUDY 独立复验通过。

    ./tools/tree_scene/scripts/stage-fidelity-live-outline.ps1 -WideChapters
    flutter test --no-pub --dart-define=WIDE_CHAPTERS=true --dart-define=TREE_FIDELITY_EXPORTED_CANDIDATE=true --dart-define=TREE_FIDELITY_CAPTURE_CONTROLS=true tools/tree_scene/fidelity_review_app_test.dart
    flutter test --no-pub --dart-define=OPEN_TRUNK_STUDY=true tools/tree_scene/fidelity_composition_test.dart

在 wide-rest-review/project 执行 flutter build apk --release --no-pub。当前机指定 ANDROID_HOME 为 C:/src/android-sdk。将产物复制到上述路径，调用 tools/tree_scene/scripts/verify-wide-review.ps1 -Apk 指定该 APK。package101.json 记录 v2 签名、标识、APK 与 38 个文件哈希。speech_to_text 的 Kotlin Gradle 插件有迁移警告。未在设备安装。四张图增加常驻解码内存，真机成本未测。章框偏大、上托枝较细、过渡叶片淡化、宽屏采样不足仍待解决。G1、A2 未过，Android、iPhone 待测。
