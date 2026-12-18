# 上冠和侧枝的早期展开

独立 LateGrowth 保留 V38 的上部木轴展宽。顶梢从第一段开始抬高，左右两侧在伸展中段分别提前，额外位移到原稿 y=911 归零。两端姿态保持不变。

同尺度上半树，210 至 237 每隔三帧，从左至右、从上至下。透明底。运行以下命令后对照 build/qa/late/opening.png 与 first.png 的 SHA256。

    flutter test --no-pub -r expanded --dart-define=CROWN_OPENING=true --dart-define=CROWN_JOINTS=true tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_live_outline_test.dart tools/tree_scene/fidelity_review_gestures_test.dart tools/tree_scene/fidelity_reading_probe_test.dart

![原版](before.png)
![当前候选](first.png)
![排除的更快抬升](fast.png)

六项通过，复跑与 first.png 哈希一致。fast 将抬升项的一减四次幂改为一减八次幂，中央叶带更直，排除。当前版本第 220 帧两龄左中、后、右前冠挂点距离约 102、110、268 原稿像素。三个部位仍共用主网格，未实现独立枝梢出生，中央仍可见成团的新叶。下一步在独立绘制路径中从各自的枝颈展开活动叶区，沿用 V34 后景补绘，对比原叶边界、分层接缝和整树短片。未切换正式页和复验包。
