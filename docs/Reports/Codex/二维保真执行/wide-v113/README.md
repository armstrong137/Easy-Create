# V113 冠层单章取景

430×839 DPR3，桌面实绘，每行从左到右，依次为第 10 至 30 章。独立示例书从第 30 章在左半屏下滑 20 次，高清点五次至根盘，逐章上滑并等镜头停稳。第十章用作双章对照。

![调整前](before113.png)
![调整后](high113.png)

原先只在框组越过安全边时约束纵向平移，单章沿用了双章下排的空位。现在在框组可放入上下各 64 的区域时用框组中心取景。稳定后纸窗、树体和命中路径共用位移。第 21、23、29 章上节承托仍显细长，顶部留白仍大，下一步须复核枝端附近叶簇和实体遮挡，不宜整体继续上移以免第 14、27 章裁冠。

先在 fidelity_visible_support_test.dart 增加稳定帧中心误差小于 0.01 的检查。原版首个失败偏差 38.9298。修复后三个视口（360×800、430×932、900×1280）相邻双向翻页及反向续接每段九帧均无越界。pan、jump、support 分别记录越界、切换瞬移和托枝可见像素。用 flutter test --no-pub tools/tree_scene/fidelity_visible_support_test.dart 复跑。独立包入口用 --dart-define=WIDE_CHAPTERS=true 跑 fidelity_review_app_test.dart。另跑 composition、wide_crown、wide_rest 三项，均通过。两文件静态分析通过。低章位临时采集脚本退出时曾有 Drift 定时器未清，后续高章位采集显式卸载组件并等帧，前后均正常退出。

V112 独立工程同步绘制源码后增量构建 release，签名和资源核验见 package113.json。仍有插件 Kotlin 迁移提示。演示库重启重置，正式入口未切换。G1、A2 未通过，双端真机待测。
