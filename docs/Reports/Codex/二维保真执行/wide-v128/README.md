# V128 窄框双章纵向间距

左为批准参考，中为默认宽框，右为独立窄框。下图按先后顺序展示。

![修改前](before128.png)
![修改后](board.png)

参照左图两章中心间距约占画高三成，在 supportStudy 四牌宽章分支使用 30% 作为试验值，短屏仍保留至少 16 的框间隔。动态托枝原本再次收紧到 16，已对该试验保留计算间距。上节随章距调整，保留下节接点。章框宽 108，章字 28，节字 19。

360×800、430×839、430×932、900×1280 两章中心距从约 220.05 分别变为 240、251.7、279.6、384。首次测试在 360 宽复现旧值。修正后四组纸窗中心命中、边界、框间不重叠及间距通过。1088×710 联审图左中两栏零差，右栏变化 53632 像素。上章仍有细枝围合，节牌相对参考偏大。

flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true 后接 tools/tree_scene 下 fidelity_composition_test.dart、fidelity_visible_support_test.dart、fidelity_wide_chapters_test.dart、fidelity_review_app_test.dart、fidelity_review_gestures_test.dart，合计 4 项通过。修改文件 dart analyze 无问题。未重跑严格检查，沿用 19/25。V127 安装包不含此变更。
