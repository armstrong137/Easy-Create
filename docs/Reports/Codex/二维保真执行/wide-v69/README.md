# V69 光脉邻域与木纹

[本轮实绘](wood-review.png) 和 [V68](../wide-v68/wood-review.png) 的第六行可见金纹周边仍有细颗粒，变化有限。第二行托枝与主干锐度和色调仍不协调。下一步应检查接枝供体和主干的同倍率实绘，避免继续用全局削弱木纹来缩小数值差。

光脉旁一列的褐色会通过旧版单点判断，反例红通道由 158 增到 174。导出时从母稿 4×4 采样区查找 alpha 至少 248、R≥180、G≥105、R−B≥85、G−B≥40 的点。距离最近点一个母稿像素内不加木纹，至两像素线性恢复。只改变新增纹理。金色叶尖也会命中，颜色不能区分所有材质。

gold69.json 对比 V68 和 V69 三个 DPR3 近景 source-detail 实绘。逐像素以 RGB 最大通道绝对差对照同镜头 master，按矩阵反投影像素中心。60213 个变色点中，48070 更近、1599 更远、10544 同差。没有变色点超出上述金色点三母稿像素，alpha 无变化。按 V68 的固定窗口复测，430 宽光脉附近平均差 2.67 降至 2.45，叶簇 0.96 降至 0.85，树皮保持 4.72。见 areas69.json。

运行 node --test tools/tree_scene/scripts/export-fidelity-reference-candidate.test.mjs，22 项通过。运行 ./tools/tree_scene/scripts/stage-fidelity-live-outline.ps1 -WideChapters 后运行 ./tools/tree_scene/scripts/audit-wide-rest.ps1。Flutter 采集通过，严格比较 13/19 通过，脚本返回 1。三视口近景补绘开关在底色和透明背景的 RGB 最大差 17–18，内部 P99 为 11–14，限值为 2 和 1。独立包核验见 check69.json。正式入口不变，G1、A2 未通过，双端真机待测。
