# V119 四区冠层色差与清晰度

第 17 章同镜头局部，依次为原高清页、母稿底色加局部明暗、关闭冠顶补绘。

![原高清页](top117.png)
![母稿底色](top119-true.png)
![关闭冠顶页](top119-false.png)

原高清页叶片与母稿局部错位，直接覆盖会把叶隙换成亮叶。360 宽 DPR1 近景最大通道差 226。新方案按预乘透明度采样母稿，保留供图覆盖率，仅叠加按透明度加权的局部明暗，限幅 ±16。该镜头差值降到 18。report.json 的 13 组原位、近景、全景最大通道差 24，透明度差 0。此项沿用原阈值 32 和 1，不能代替 25 项严格检查。

原高清页前景叶尖和叶脉更清楚，试验版冠顶叶片明显偏软，拒绝替换默认导出。下一步用同一叶簇的叶尖、叶隙和主脉做局部配准，先对照这三张图复核锐度，再复验四区、全景恢复和严格检查。不得直接放宽色差限制。

在仓库根目录运行 node tools/tree_scene/scripts/export-fidelity-full-uv.mjs build/qa/study119 --canopy-study 可导出独立候选。将 tree_fidelity_candidate 下四张 *-canopy.png 放入 V118 复验工程对应目录，沿用相同的 tree_branches.json 作为 tree_soil.json。运行 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true tools/tree_scene/fidelity_wide_rest_test.dart tools/tree_scene/fidelity_wide_crown_test.dart。28 项导出测试、6 项联合回归通过，重新导出的四页哈希一致。52 项包文件校验见 package119.json。
