# 活动叶外缘补绘复核

运行 ./tools/tree_scene/scripts/stage-live-canopy.ps1 同步预览素材，再执行以下命令。

    flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_live_preview_test.dart

固定 V40 八龄、三风角、1088×960 采样。每次先关闭 growTips 重跑原有检查，原 alpha 至少 248 且结果低于 128 的计数必须为零。再开启外梢退让，沿四邻域通过所有从 alpha 至少 128 降至 128 以下的像素，检查是否接到原有且当前仍存在的透空处。没有连到的高覆盖损失像素计为孤立，要求为零。此处连通不证明木纹、颜色或实际手机效果合格。

JSON 每行为帧号、无风相对无展叶网格的 RGBA 变化数、三种风角累计的高覆盖损失像素、其中孤立像素。first.json 仅按远端探测，第 222 帧有 66 个孤立像素。near.json 仅向外探测两纹素，第 234 帧仍有 3 个。fold.json 为当前结果。图中每两行上为原网格下为展叶，顺序见 JSON。

![同帧实绘](fold.png)

当前在外梢沿枝向检查近端及五个等距位置。共 120 个高覆盖损失像素均接原有透空。未验证每一处木纹，额外纹理读取成本待测。变化只及叶梢，中央仍是原有大面积叶形。后续应把中央成熟木枝和附着叶丛从同一可见层分离，单独检查无遮挡木枝母稿，再制作按枝序展开的叶层。不要继续靠缩小三个外梢解决整冠问题。
