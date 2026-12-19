# V135 先显露枝颈

以 V134 为对照。flutter test --no-pub -r expanded --timeout 10m --dart-define=WIDE_CHAPTERS=true --dart-define=EXPORT_FRAMES=true tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_growth_test.dart 五项通过。入口测试临时副本只将输出改至 build/qa/wide-app135。151 张生长和 11 张回程 PNG 对比 SHA256，仅生长 106 至 115 有变化。growth.mp4 按 30 帧每秒回看，非设备帧率。

两张图按行显示 106 至 117 帧冠部。rejected.png 首版将前冠延迟，在 110 至 112 帧新增 144、95、18 像素孤立区域，已淘汰。crown.png 改为下方枝颈先展开，枝身和叶片共用同一显露范围。connected.txt 每行依次为帧号、原版、新版。数组首项为整帧绿色通道低于 220 的像素数，后续是排除主体后面积至少 12 的最大三个八连通区面积。106 帧原有两个小区消失，107 至 113 帧未检出该规模的孤立区。此项无法识别被旧冠遮挡的断枝。

第 107 帧侧梢减少，108 至 112 帧中央裸枝仍密。下一步按原稿木枝分叉划分细梢，复查半帧显露和旧冠撤去时的遮挡。回程章框遮挡仍在。未重跑静态严格检查，沿用 V134 记录 19/25。正式入口及 APK 未更新。
