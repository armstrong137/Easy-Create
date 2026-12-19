# V134 整树发育和回到全景

基线 c163f3e8。运行 flutter test --no-pub -r expanded --timeout 10m --dart-define=WIDE_CHAPTERS=true --dart-define=EXPORT_FRAMES=true tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_deep_reading_test.dart，3 项通过。本次用临时副本仅改输出目录为 build/qa/wide-app134，避免混入旧帧。

growth.mp4 为 1088×1446 的 151 帧等树龄采样，30 帧每秒仅供回看。age.png 每隔 15 帧取样。crown.png 按行排列第 104 至 115 帧，从零计数。第 107 至 112 帧主干两侧集中出现细密裸枝，随后才明显展叶。下一步分离后冠和前冠的木枝显露时序，对照第 104 至 125 帧，检查枝颈是否连通、是否成团及成熟端点是否零差。

zoom.mp4 为第 30 章回到全景的 11 帧 860×1678 实绘，每 32 毫秒采样，zoom.png 逐帧排列。章框持续遮挡中央分叉。下一步按三种宽度复核章框与分叉的重叠，保持字号与纸窗命中，不缩小章框规避遮挡。两片均已完整解码，不能据此判断真机性能。

tools/tree_scene/scripts/audit-wide-rest.ps1 返回失败。strict.txt 与 V126 逐行一致，19/25。三宽同源检查零差，高清开关在有底、透明底均超差。G1、A2 未通过，正式入口不变，Android 和 iPhone 待测。
