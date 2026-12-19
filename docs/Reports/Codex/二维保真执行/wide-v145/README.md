# V145 双章翻页首帧

V144 的翻页图提示托枝突变。独立阅读组件对树体原点和镜头做了 320 毫秒补间，但传给 drawSupports 的上下章坐标直接取目标章节。现在成熟双章下章取当帧镜头挂点，上章按相同时间曲线移动，选中上章时节枝复用上章起点。保留原章节 ID、章框宽度和生长逻辑。

## 复现和验收边界

在 430×839 窄框样例进入第十章第二节并退出，再滑往第九章。调用实际组件绘制回调，固定上章框端为 (960,780)，传入下章坐标并将下章绘制进度置零。对 1088×1446 画布取 alpha 大于 127 的所有像素位置，要求非空且首帧与切换前逐点相同。68ebefb2 在该断言失败。此检查隔离上章木轴，不包含移动框端、选中光、遮挡或整屏连续性。

复测命令如下。

~~~powershell
$tests='composition','visible_support','wide_chapters','review_app','review_gestures','twigs','wide_crown','deep_reading'|ForEach-Object {"tools/tree_scene/fidelity_${_}_test.dart"};flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true @tests *> build/qa/reg145.log;Get-Content build/qa/reg145.log -Tail 4
~~~

独立包签名和资源见 package145.json。后续用同一交互录制完整画面，分别在标准框与窄框核对上下章接点、144 毫秒折返和跨入冠层的遮挡。V142 严格检查仍为 19/25，G1、A2 未通过，正式入口未切换，Android 与 iPhone 待测。

V145 成熟双章托枝起点跟随镜头移动。430 宽窄框第十章至第九章上章托枝首帧覆盖检查由失败转为通过。八项联合回归、两文件静态分析、独立包 v2 签名及 52 项资源核验通过。整屏折返待审，正式入口未变，G1、A2 未过，双端待测。
