# 冠部木枝与分区展叶

以 mature-reference-cutout-v1.png 为输入，通过内置图像生成工具去叶。原始返回见 assets/source/magic_tree/fidelity_v1/raw/mature-bare-candidate-v1.png 及同名提示词。SHA256 为 30301bb24101ab5092631ed17789672d9d6f8b112b32a334bd3b01ef594b7d8f。1088×1445，比母稿少一行，按左上角对齐，各用自身纹理高度。三个枝颈 (226,683)、(514,236)、(851,685) 的源图 alpha 为 253、251、249。未证明全部木纹配准。该候选未列为通过资产。

独立六冠预览保留连续网格，冠内按投影前的九处枝点到像素的距离决定局部展叶时间。原稿 y=830 至 900 交还原材质。两层纹理局部按预乘颜色插值，尚未逐片绑定叶柄。V41 的无木枝样件仍单独回归。

    ./tools/tree_scene/scripts/stage-live-canopy.ps1
    flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true --dart-define=WOOD_FILM=true tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_live_preview_test.dart
    ffmpeg -framerate 22 -start_number 210 -i build/qa/late/wood-film/%03d.png -frames:v 91 -c:v libx264 -crf 14 -pix_fmt yuv420p wood.mp4

[无风连续实绘，树龄 .70 至 1](wood.mp4)。每两行上为 V41，下为本次候选。first.png 为五点初稿，wood.png 为九点结果。wood.json 依次为帧号、1088×1446 全图差异像素、从 y=1000 起差异像素。12 次抽样下部零差，第 273 帧全图零差。两项测试通过。

![同帧对照](wood.png)

第 213 至 228 帧旧版中央叶团在新版转为木枝，第二版比初稿更早在两侧发叶。仍可见初期大量细枝和局部径向展叶边界。下一步核对第 241 至 243 帧快速变化处、接枝木纹与风动下的实际遮挡；未接入章节阅读、正式页或 V32 包。未通过 G1、A2，双端待测。
