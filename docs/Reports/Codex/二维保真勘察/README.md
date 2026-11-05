# 同源保真实验及源稿审查证据

2026-11-05，本机Flutter3.44.4，Windows无界面测试渲染器。不是手机/浏览器/完整树动画验收。

`最新样件-成熟.png`与`最新样件-枝牌.png`、两个`.mjs.txt`是调查当时最新实验的只读证据快照，源路径及哈希见`source-snapshots.json`。原文件含任务开始前的未提交工作，未混入本次源码提交；快照使根因结论不依赖以后会变化的工作区。

`direct.png`为原尺寸图片直绘，`mesh.png`为两三角恒等UV绘制。`pixel-comparison.json`记录与批准正视PNG解码RGBA的比较，均为0误差。输出PNG压缩哈希不同于源文件不代表像素变化。

可在项目根目录完整复跑，不修改生产源码：

```powershell
New-Item -ItemType Directory -Force -Path build/qa/render-fidelity-investigation | Out-Null
Copy-Item -LiteralPath 'docs/Reports/Codex/二维保真勘察/fidelity_test.dart.txt' -Destination build/qa/render-fidelity-investigation/fidelity_test.dart
Copy-Item -LiteralPath 'docs/Reports/Codex/二维保真勘察/compare-probe.mjs.txt' -Destination build/qa/render-fidelity-investigation/compare-probe.mjs
flutter test --no-pub build/qa/render-fidelity-investigation/fidelity_test.dart --reporter expanded
node build/qa/render-fidelity-investigation/compare-probe.mjs
```

预期：Flutter测试1项通过；Node两个输出均maxChannelError=0且退出0。参考图哈希改变时不能沿用本轮指标，应新建对照。

`源稿合成审查.png`为Chrome156实际source-over合成，逻辑1440×1660、DPR1：成熟v2、幼苗v2、冠枝v2分别在羊皮底#faf5eb和深底#181818显示，源PNG不变。此图用于核对alpha在实际合成中的表现，不能作为Flutter或真机通过证据。raw预览若忽略透明度会露出原RGB背景，应检查alpha合成后结果。
