# V118 独立复验资源与冠层复查

高清首屏原先提前读五张木干页并合成母稿对照。现进入相应模式时加载，退出母稿及窄框后释放。生长书回示例书时释放六张专用图，保留仓库和共用母稿。按宽高乘四估算，高清首屏减少约 36 MiB，退出生长书另释放约 29.09 MiB。重新进入需等待解码。实际内存和等待时间待真机测量。

旧版首屏读五页、返回示例书后幼苗未释放均已复现。睡眠中断后重跑，三视口 28 张新截图的哈希与 V117 全部相同，见 before118.txt 和 after118.txt。入口测试核对母稿、五张图和六张生长图的 debugDisposed，重新进入树龄 100%，第 5 章第一节保留。独立 APK 资源和签名见 package118.json，构建提示 SDK XML 版本差异。

## 仍失败的整树检查

fidelity_wide_rest_test.dart 原先只允许十页，改为明确核对十页木纹及四区冠层的 ID 与顺序。V117 同一批高清资源在 360 宽 DPR1 近景开关补绘最大通道差 226，原阈值 32，见 beforeColor118.json。此前的轮廓和全景检查没有检出该颜色差异。

![保留的第17章高清冠层](top117.png)
![已拒绝的亮度残差试验](top118-true.png)

临时用 readingTrunkDetail 的非木纹增强分支提取亮度残差，六组近景峰值 17 至 29，见 residual118.json。左冠与冠顶页中心 alpha 为 0，叶缘模糊，拒绝该版，恢复原导出器和全部 V117 页面。下一步检查母稿叶片边缘和供体内部纹理的局部配准，按同一视口同时跑两项检查，不得放宽阈值。

复跑 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_wide_crown_test.dart tools/tree_scene/fidelity_wide_rest_test.dart 。入口、四冠通过，整树颜色仍失败。另测 composition、twigs、visible_support、wide_chapters 通过。正式入口未切换，G1、A2 未过，双端真机待测。
