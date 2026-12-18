# V57 独立 Android 高清阅读复验

本地文件 build/qa/fidelity-execution-baseline/wide-rest-review/G1-wide-v57.apk，基于 b69bf15 的树体、入口和托枝代码。安装标识 com.easycreate.fidelity_live，与 V46 相同，安装会更新旧复验应用。独立内存数据库，重启重置。release 构建沿用复验工程调试签名，仅供测试。正式应用未切换。未执行设备安装。

[签名、包与文件 SHA256](apk.json) / [Flutter 桌面参考对照](reference-review.png)。清单 20 页与 12 个辅助文件逐项比对复验工程，另核对字体、检查 arm64 应用库和冠层着色器存在。保留旧主干文件但不再整目录打包。反例 V46 被新清单拒绝，报告 reading-trunk-detail.png 与 wide-trunk.png 不同。入口与 11 个试件模块、渲染文件均对照工作区哈希。构建日志有 speech_to_text 的 Kotlin Gradle 插件迁移警告。

复跑前将 ANDROID_HOME 和 ANDROID_SDK_ROOT 指向本机 SDK，当前为 C:/src/android-sdk。复建使用新文件名保留原包。

~~~powershell
./tools/tree_scene/scripts/stage-fidelity-live-outline.ps1 -WideChapters
$r = 'build/qa/fidelity-execution-baseline/wide-rest-review'
Push-Location "$r/project"
try {
  flutter build apk --release --no-pub
  if ($LASTEXITCODE) { throw '构建失败' }
  Copy-Item build/app/outputs/flutter-apk/app-release.apk ../G1-wide-recheck.apk
} finally { Pop-Location }
./tools/tree_scene/scripts/verify-wide-review.ps1 -Apk "$r/G1-wide-recheck.apk"
flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true --dart-define=WIDE_CHAPTERS=true tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_live_preview_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_live_outline_test.dart tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_twigs_test.dart tools/tree_scene/fidelity_wide_rest_test.dart
flutter test --no-pub -r expanded --dart-define=PAIRED_SUPPORT=true tools/tree_scene/fidelity_review_gestures_test.dart
~~~

联合 8 项通过，旧双牌手势 1 项另跑通过。桌面结果不证明手机表现。双端待测项目包括打开示例书、回滑至第十章观察框尾、双击节牌编辑返回、全景切换、生长书从空白追加到成熟，按手册收集静帧、录屏、耗时和内存。章框遮挡、高位地线补偿和补绘开关差异仍待解决，G1、A2 未过。
