# V139 宽叶底色与叶脉

第十章 430×932 三倍密度近景裁片，原点 (570,180)，原尺寸 300×290。左为 V138 在用页，中为仅按三像素近邻判断的首轮，右为同时考虑一像素细脉的第二轮。

![同位置实绘](leaf.png)

原实现把六像素外的叶隙算进宽叶内部反差。新增均匀亮叶与暗背景反例，原母稿灰度 100 被抬到 115，修复后为 100。只改 --canopy-study，默认导出、APK 和正式入口未变。首轮仅用近邻使四区原强横向纹理减弱约 4%，淘汰。第二轮减弱约 1.6% 至 1.8%，叶脉仍偏软，暂不选入复验包。

三份区域统计 wide-rest、rest139、rest139b 依次为原页、首轮、第二轮。逐行字段为视口宽、母稿分区起始 y、样本数、绿值差绝对值超过 2 和超过 16 的数量、后者中四邻差值与中心差值相距不超过 3 的数量、平均有符号差、平均绝对差及实绘平均横向绿值梯度。比较羊皮底 scene 与 base，排除一像素外圈，透明底 base 的 alpha 至少 248。母稿 y 以 436 分界，含框和枝干，不能等同于纯叶片。900 宽不覆盖上区，空集均值记 NaN。430 宽上区大于 16 的数量从 65401 降到 52813，横向梯度从 10.662 降到 10.551。

tiles.txt 各列为页名、透明度变化数、绿值变化数、两点 alpha 至少 248 的横向像素对数、原版和第二轮平均绿值绝对差、原差至少 20 的对数以及该子集两版平均差。

复跑 node --test tools/tree_scene/scripts/export-fidelity-reference-candidate.test.mjs。用 node tools/tree_scene/scripts/export-fidelity-full-uv.mjs build/qa/study139b --canopy-study 导出。复制 V138 独立工程的 tree_fidelity_candidate 到 build/qa/tiles139b，只替换四张冠层页和 tree_soil.json 对应哈希。临时副本中将 fidelity_wide_rest_test.dart 输入改为该目录，输出及 audit-wide-rest.ps1 比较目录改为 build/qa/rest139b。两轮分别存放，未改阈值。整屏结果见 strict-first.txt 与 strict.txt。G1、A2 未过，双端待测。
