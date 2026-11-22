# 共享图集整树首轮：拒绝

完整样件包含幼苗、中龄、成熟、真实承托枝牌近景和 41 帧连续成长短片。同一 560×700 镜头与材质，画面显示树龄与演示时间。视频 8 fps，实际解码 5.125 秒，并查看 2.5 秒中段。

首轮实际图中，远端冠簇挂在细梢，素材基点也过细，存在可见接合缝；主干细直、冠顶尖、根部薄片感和木框板状感仍未达到参考。首轮视觉拒绝。

## 归档来源和轮次纠正

首次完整采集没有及时独立保存，挂点修改后覆盖了 build 输出。本目录为**首次参数的精确重采**，不冒充首次图像原文件：首轮输入元数据 SHA256 `4d2c852486c82f03789801bd4be18e7d666faaebdbda2611bf6fc874cc242ab9` 与首次成功采集前的审计输出一致，网格 SHA256 为 `d63d99da7e95592e6898a966108b76572cd518cbe4891a40157ef0cb847ddbe6`。

挂点修正前后各有完整四图和短片，应计两轮；此前口头称修正后“仍为首轮、剩一次”不准确。本轮与[第二轮](../共享图集整树第二轮/README.md)均已拒绝，整树方案已淘汰，没有第三轮修改机会。十六套旧方案继续淘汰，连同本套当前共十七套完整方案两轮拒绝。

## 实现与验证范围

左主枝复用主干九点接边，承托木牌复用右母枝五点接边。1929 顶点、3400 三角、八个木质归属域，实际父子接合 52 条共享边。木体使用同一固定图集，冠层由九种已有局部冠簇的 11 个实例挂在当前网格顶点上，纸面从真实木牌面内展开。没有按阶段换整树图片。

1400×1440 图集全像素不透明，UV 在界内且非退化；三个完整顶点插值区间通过原 Float32 误差界。源图实体基点不等于最终像素可见连接，此轮实图的细梢接合缝必须计为失败，不能用 alpha 或共边检查代替视觉。

原固定投影 UV 在左主枝端越界，已在首次完整成功采集之前将左域固定压缩 7%，所有年龄共用同一组坐标，没有按年龄截断取样。三个旧局部入口的 12 张 PNG 哈希回归一致。

## 复现

```powershell
& 'D:\Node.js\node.exe' tools/tree_scene/scripts/build-shared-atlas-tree.mjs
& 'D:\Node.js\node.exe' tools/tree_scene/scripts/audit-cage-intervals.mjs build/qa/shared-atlas-tree-proof
& 'D:\Node.js\node.exe' tools/tree_scene/scripts/probe-transported-bark.mjs --tree
& 'D:\Node.js\node.exe' tools/tree_scene/scripts/audit-shared-bark-chart.mjs build/qa/shared-atlas-tree-first-review
```

本目录保留实际图集、网格、坐标、结果、短片及哈希清单。正式页面未接入，A2 未通过，A3 至 A6 未完成。
