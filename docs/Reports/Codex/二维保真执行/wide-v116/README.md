# V116 当前母稿右上冠阅读细节

![第 21 章原倍率左 V115 右 V116](panel116.png)

旧版高清清单十页覆盖木体和枝肩，冠缘直接放大母稿。430×839 三倍密度实测投影为 0.79044×3，246 个源像素投影约 583 像素。此前 upper-crown-tile 参考 mature-master-v2，与当前 mature-reference-cutout-v1 不同。本次以当前母稿 [632,224,246,246] 的原位裁区 guide116.png 为输入，用内置 imagegen 补绘 1254 方形候选，保留原始透明度。源稿未正式准入。

右上冠按 5.098 倍源密度导出，沿四边 2 至 20 个母稿单位渐入，复用阅读层 srcATop。叶脉和枝皮更清楚。生成稿改变了部分叶片和斜枝的内部形状，叶缘仍有软边，底部与邻区的清晰度落差可见。下一步须在相邻冠区继续比对叶群位置和遮挡，避免跨过主枝与叶缘。新增页解码约 6 MiB，真机开销待测。

![第 23、29 章同一叶丛](adj116.png)
![第 10 至 30 章](high116.png)

- 旧工程缺页时新增测试失败。用 node tools/tree_scene/scripts/export-fidelity-full-uv.mjs build/qa/export116 --wide-chapters 导出。与 V115 对比只有右上冠为新增页，其余页哈希一致。独立工程用 tree_branches.json 作为 tree_soil.json，加入 east-canopy.png。
- 在 V115 六项复验命令上执行，新测试在透明背景对照只移除右上冠的清单，第 21 章近景至少 5 万像素变化、无越界、alpha 一致，全景零差。带背景的组件实绘另有 180560 点变化，见 compare116.json。三视口翻页无越界。六项通过，Dart 静态分析及 Node 语法检查通过。
- 增量工程沿用了 V115 的 pubspec.yaml 显式资源列表，两次漏页均被 verify-wide-review.ps1 拒绝。按 stage-fidelity-live-outline.ps1 的 scene.pages 补齐列表，重新打包后核对 release 签名与 49 项哈希，见 package116.json。正式入口未切换，G1、A2 未过，Android 和 iPhone 真机待测。
