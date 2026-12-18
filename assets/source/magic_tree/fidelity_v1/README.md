# 二维保真重建源稿包

2026-11-05按用户“先查根因，素材不足先补素材，最终效果不要求3D”的要求预制作。使用imagegen技能和内置image_gen，未使用付费CLI/API后端，未覆盖旧图，也未在本地重绘PNG。

实施入口：[详细执行计划](../../../../docs/superpowers/plans/2026-11-05-魔树二维保真重建执行计划.md)。本包是制作输入，**不是已经验收的运行时资产**，A2仍未通过。完整尺寸、SHA256、alpha统计及逐图用途见[manifest.json](manifest.json)；每张源稿都有同名`.prompt.txt`。

当前清单共七类、108 个源稿版本。mature-ground-soil-v1 为成熟阅读根趾前景对照，未准入。原独立章框1086×1448、节框1138×1382，作为历史阅读近景输入。近景仍按裁切后实际有效像素和任务2预算检查。

2026-12-18 chapter-slender-support-v1.png 为承托构图对照单独生成，参照批准承托近景缩览。中央 x∈[210,430)、y∈[260,870) 有 75 个 alpha 1 像素，使用实际空窗环网格。只在 122 逻辑像素高的纸窗构图中使用，不能代替 180 宽章框原稿。

2026-12-18 手机下章候选 chapter-oak-support-v1.png 为独立生成的 1254×1254 橡木底托。实测环宽 986 像素，内窗中央 x∈[280,750)、y∈[280,950) 有 15318 个非零透明度像素，最高 alpha 2。原图保留，按实际开孔绕窗三角化，禁止直接叠放矩形纹理。宽屏与全景继续使用各自原素材。

2026-12-03 归档的新三龄静态候选用 `raw/mature-reference-cutout-v1.png` 和 `raw/middle-reference-bridge-v1.png`，幼苗沿用现有短根合成候选。新左右框为 `raw/chapter-compact-support-v1.png` 和 `raw/section-compact-support-v1.png`，实绘须按各自空窗裁切及铺纸。根颈补绘源稿 `raw/mature-root-neck-detail-v1.png` 对应成熟母稿 (435,1025) 起的 210 × 210 区域。右前冠叶簇及木体供体仍有移层断缝，作为诊断保留。生成所用裁片与坐标网格放在 `review-inputs/`，对应关系见清单。上述文件均标为候选，手机整体造型和画质尚待验收。

从仓库根目录运行 `node tools/tree_scene/scripts/export-fidelity-reference-candidate.mjs`，以已登记的 PNG 重新导出幼苗、中龄与成熟的整页静态场景。输出为 `build/qa/fidelity-reference-candidate/` 下的三个清单及纹理。脚本核对输入 SHA-256，并用仓库审计检查实际环网格、纸窗和端口。幼苗保留移动复验包的原页、取样范围和落地坐标。

运行 `node tools/tree_scene/scripts/export-fidelity-reference-candidate.mjs build/qa/fidelity-reference-layered --layered` 时，成熟清单额外导出四张原位可见分区页和根颈高清页。完整母稿留在导出目录供离线审计，组件运行时按照清单合成四层。移动复验打包时只需四层，不需重复打包整图。

| 类别 | 优先版本 | 用途 |
|---|---|---|
| 成熟统一母稿 | `raw/mature-master-v2.png` | 粗曲干、宽冠、根系前后层次及统一光向的完整设计候选 |
| 独立幼态 | `raw/seedling-short-root-candidate-v1.png` | 当前三龄审查使用短根合成候选，保留细根分叉和根间留白 |
| 中龄 | `raw/middle-low-branches-candidate-v1.png` | 当前三龄审查使用低位主枝候选，右侧内冠覆盖和实体枝条对应仍待验证 |
| 隐藏木体补绘 | `raw/wood-hidden-source-v1.png` | 叶后木体延伸输入；AI补画不等于母稿可见像素 |
| 分层冠枝 | `raw/canopy-depth-source-v2.png` | 六件不同冠枝的隐藏延伸和前后层次输入 |
| 枝框 | `raw/plaque-sheet-v2.png`及独立detail版本 | 两侧不同光向关系的承托框；近景使用独立大图，四件sheet作变体/布局输入 |
| 纸面 | `raw/parchment-source-v1.png` | 无文字纸纹，最终按实际框窗路径裁切 |

幼龄、中龄、成年是独立生成的**设计基准**，尚未配准为同画布、同枝条身份与同拓扑姿态。禁止把它们直接作为运行时阶段图交叉淡入，也不能把成年图压小当幼苗。

新版改进了成年稿边距、幼苗空隙、框窗残留及冠枝alpha。旧版本作为重做依据保留，manifest标为superseded，不作为当前选用源稿。

透明PNG的RGB在alpha=0或接近0处可能仍含黄绿背景颜色。**不能只看忽略alpha的RGB预览判断是否有整块底色**，应在黑、白、羊皮三种底上按source-over实际合成。已实际用Chrome做黑/羊皮两底检查，截图见[源稿合成审查](../../../../docs/Reports/Codex/二维保真勘察/源稿合成审查.png)。此截图只证明这些源稿在该浏览器里的透明合成表现，不证明Flutter动画或手机性能。

必须处理的边界：

1. 成熟叶冠偏暖偏金，风格准入仍需与批准橄榄叶参考并排。成熟v2实际alpha≥8包络约为(68,72)—(1187,1178)，不能把提示词要求8%边距写成已达8%。
2. 早期幼苗源稿有土石小岛。当前短根候选的三底全景可辨认独立幼枝和根间留白，接地观感仍需在正式空书取景验证。独立幼龄材质与成熟局部域需建立真实发育映射。
3. 木体/冠枝补绘只能填隐藏缺口；可见区域优先用成熟母稿原像素，不能用AI重画冒充无损提取。
4. 框窗部分像素仍可能alpha=1。运行时用实际开孔的环网格排除窗内纹理三角，孤立框的实渲窗内必须为0；不能靠低透明度掩盖污染。
5. 源图实际原生像素以manifest为准，未放大伪造4K。四件sheet单件的有效分辨率不足以代表DPR3阅读近景；独立detail源也要按实际框宽复核。
6. 独立预览已验证成熟原位分层、四块纸窗和文字。三龄三底对照显示中龄右内冠仍有宽空窗，需在素材准入时明确原有负空间，并核对后续新增冠簇所需的实体端口和隐藏遮挡。整套三龄基准和 G1 尚未冻结，持续发育、正式页面命中和双端验收仍按计划门禁执行。

本包新增素材不重置历史十七套完整方案的淘汰轮次；它尚未形成新的完整运行时候选。

2026-12-18 新增 section-bud-support-v1 和 section-flat-support-v1 两份 1254×1254 候选，挂点 alpha 均为 252。中央区域 [780,1000)×[320,920) 分别有 1035、22099 个非零像素，最高 alpha 为 1、2。对照模式沿开孔布网，保留原 PNG。

2026-12-18 chapter-middle-oak-v1 基于原橡木框补绘中龄树皮，原生 1254 方图，实框宽 984。仅供标准阅读短横屏及手机紧凑下章。成熟仍用 chapter-oak-support-v1。

2026-12-18 mature-left-airy-v1 为 1774×887 的成熟左中冠疏枝候选，依据 review-inputs/mature-left-airy-reference.png 补绘。只在隔离测试中评估遮挡，未替换原位分层。

2026-12-18 mature-right-airy-v1 为 1254×1254 成熟右冠上扬疏枝候选，依据 review-inputs/mature-right-airy-reference.png 补绘。用于 tree_airy.json 独立阅读对照。
