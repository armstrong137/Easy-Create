# V80 正视母稿中央分叉木纹

[整体与参考](reference-review.png) · [430 宽左旧右新](joint80.png) · [定点母稿](base.png) · [定点实绘](runtime.png)

旧 central-main-shoulder-reference 以方形 mature-master-v2 为基准，不能沿用其坐标。首次补绘在当前正视母稿 (583,530) 附近覆盖为零，已撤下。新参考取 mature-reference-cutout-v1 的 [448,392,192,192]，Flutter high 绘制为 768 方形输入。imagegen 新供体原生 1254 方形，每母稿像素 6.53 源像素。提示、哈希、输入和原图见 fidelity_v1 的 mature-central-fork-v1 记录。

仅 --wide-chapters 加载第十张细节页。按两图下部木干交集限定范围，沿用明暗脊、金纹和透明保护。有效区域约 [510.16,513.26,66.14,68.29]，144972 个非零透明度纹素。全页解码约 6 MiB，后续可在不改变采样相位的条件下压缩透明边界。新增测试保留九页并检查新页密度、(538,549) 附近木心覆盖和外围零覆盖。

metric80.json 在裸树近景 [510,578] × [512,570] 对照母稿，360 和 430 宽分别有 8673 和 12444 像素发生变化，alpha 无变化。430 对 V79 全图 14140 个变化点全部在 [509,579] × [511,585]。900 宽第五、十章上界约 y=583，未拍到该区，不计作此处验证。另以相同倍率 4.963235378265381、起点 (496,500)、480×440 画布调用 drawReadingTree 和同投影 drawSource，runtime.png 与 direct.png 哈希相同。可见木心纵纹增强，边缘叶片仍偏软。

stage-fidelity-live-outline.ps1 -WideChapters 后运行 audit-wide-rest.ps1。实绘采集通过，严格对照退出 1，19/25，补绘开关仍超限。360 宽有底近景内部 P99 从 10 升至 11，三宽峰值仍为 17–18。24 项 Node、7 项 Flutter 和静态分析通过，APK 已校验。正式入口未切换，G1、A2 未过，双端待测。
