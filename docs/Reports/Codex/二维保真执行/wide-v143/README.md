# V143 左上疏枝与章框留白

![独立示例书第十章窄框，左 V138 右 V143](compare.png)

![左为批准承托，中为计划宽框，右为窄框对照](board.png)

固定疏枝在 430×839 窄框上方被截断，DPR3 画面顶部六行检出 401 个实体像素。直接下移会在 360 宽围住章框，已淘汰。现在缩放前将上章框顶与 64 逻辑像素操作边之间的空间反投影到树体，按留白高度定标，保持原图比例，枝根收在木干后。只对独立窄框近景生效。章字 28、节字 19、原命中路径和默认宽框不变。

四视口上章框右边界以左的顶边六行 alpha 大于 128 的像素均为零，64 逻辑像素下方至框顶的实体数分别为 10964、12810、21270、19760。框侧透空和托枝厚度原断言通过。四视口两框宽回到全景八组与基准零差。独立入口 28 张 compare 图片对 V138 逐张核对 SHA256，仅三种宽度的窄框近景改变。联审图左中两栏与原版零差，右栏改变 8640 像素。与批准图相比，疏枝叶团仍偏小，章框占比和下章承托仍有差距。连续翻页时枝根相对树皮的运动待复审，独立窄框 108 不替代计划宽度。

联合回归 8 项通过，四份修改源码和独立应用入口 dart analyze 通过。

~~~powershell
$tests='composition','visible_support','wide_chapters','review_app','review_gestures','twigs','wide_crown','deep_reading'|ForEach-Object {"tools/tree_scene/fidelity_${_}_test.dart"};flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true @tests
~~~

独立工程同步 illustrated_art_asset.dart、illustrated_art_tree.dart 和 fidelity_open_trunk.dart，沿用 V138 素材。release 构建和 verify-wide-review.ps1 校验结果见 package143.json。未切换正式入口，严格检查沿用 V142 的 19/25，G1、A2 未通过，Android 与 iPhone 真机待测。
