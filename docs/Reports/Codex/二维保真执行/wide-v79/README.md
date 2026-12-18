# V79 选中托枝光纹

[整体与参考](reference-review.png) · [V78 左与 V79 右](joint79.png) · [淘汰的亮带](rejected.png)

上一版框体有亮纹，延伸托枝没有接收选中状态。高清独立阅读把同帧 active 交给 drawSupports。沿托枝原稿 33 个截面木心，在原页、预滤页和三层缩小页的上部准备暖光，使用同一网格、揭开位置、纹理坐标和遮挡。五张额外 RGBA 页估算 7.49 MiB，不含驱动分配。disposeSupports 释放。未测设备峰值和加载耗时。

单枝实绘先复现暖色增量为零。首个运行时局部图层使半透明像素 158 变为 157，已弃用。缓存首版亮带过粗，430 宽根颈红色增量峰值 185，原检查要求小于 64。现为 51，往框侧为 192，大于 160。实绘中仍可见接头局部渐隐，木纹和框纹密度不同，尚未达到批准效果。三宽近景对 V78 的变化边界和像素数见 change79.json，warm 表示红增量大于 20 且绿增加。

运行 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true 对 fidelity_twigs、fidelity_visible_support、fidelity_reading_density、fidelity_wide_chapters、fidelity_live_rest、fidelity_review_app、fidelity_live_outline 的测试。七项通过。单枝六组生长和采样组合检查未选中不变、选中 alpha 不变和暖色可见。七文件静态分析通过。复用 V78 未变的独立工程资源，同步三个运行文件后构建并用 verify-wide-review.ps1 校验。

audit-wide-rest.ps1 仍返回 1。19/25 通过，高清补绘开关六项峰值 17–18、内部 P99 10–14。未改阈值或正式入口。下一步核对主干、托枝和牌框源图的清晰度差，复验整树和最大近景。G1、A2 未过，双端真机待测。
