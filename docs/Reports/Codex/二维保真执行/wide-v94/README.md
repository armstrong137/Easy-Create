# V94 疏冠右肩叶缘

board.png 上行为原疏冠，下行为加叶缘，同镜头第十章，左起 360×800、430×839、900×1280。两档手机的右肩硬切口已被叶缘遮住，细叶与主冠大叶的尺度差异仍明显，顶部密度仍高。宽屏近景未覆盖此处。保留独立对照，下一步按批准参考复核整冠尺度及成组留白，不能凭局部遮盖判定整体通过。

在 V93 复验工程基础上执行 node tools/tree_scene/scripts/export-fidelity-full-uv.mjs build/qa/direct-grain --direct-grain，再执行 flutter test --no-pub tools/tree_scene/fidelity_wide_crown_test.dart。新清单 tree_fringe.json 单独使用后绘叶缘，不清除原树。旧 tree_airy、tree_branches、tree_soil 三份清单导出前后 SHA256 一致。

新图 1254 方形，投影宽 206。右肩前七段各取 100 点，全部 alpha≥128，694 点≥240。report.json 按屏宽和全景进度索引。前三项为原冠与疏冠差异像素、移出和移入 alpha≥128 的像素数，后两项为加叶缘后的差异和移入数。近景 DPR3，其余 DPR1。三种屏宽各三档四窗坐标一致，全景零差。静态分析和 38 项回归通过。未重跑批准参考严格比较，V93 的 19/25 不能算作本版通过。未更换 APK 和正式入口，双端待测。
