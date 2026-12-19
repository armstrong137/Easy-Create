# V151 跨页金线与原画木片

[整屏对照](reading.png) 左为现用图，右为新原画。第十章近景，430×932 三倍密度，缩略显示。

以下四格按左上、右上、左下、右下顺序为关闭补绘、V148 现用、直接使用配准后的旧供图、直接使用配准后的新供图。母稿窗口 x=455 至 555，y=775 至 845，原尺寸截取。

![900 宽](900.png)
![430 宽](430.png)
![360 宽](360.png)

## 取舍

先对旧供图按金线横截面亮度分位尝试匹配。第一轮出现[木片横向折曲](first.png)。第二轮把移动限制在金线附近，形变减小，但 900 宽亮区交并比从直接配准的 0.5580 降至 0.5133，见[第二轮实绘](limited.png)、[测量](limited.txt)和[严格比较](limited-strict.txt)。停止变形方案，移除试验实现。

重新补绘一张 1536×1024 候选，记录在 assets/source/magic_tree/fidelity_v1/review-inputs/mature-trunk-bridge-v2.png 及同名 prompt.txt，未准入。使用内置 imagegen，第一张参考是母稿 [420,750,160,110] 放至 480×330，第二张为旧供图缩至宽 480。新旧两图用相同局部配准、原有覆盖页和相同 Flutter 绘制路径。两页相对现用遮罩 alpha 差异均为零。按 V150 的供图回采方法，亮区平均绿差从旧供图 54.11 降到 22.57。

[实绘测量](metrics.txt) 每行依次为宽度、模式、亮像素数、与关闭补绘亮区的交并比、原亮区平均绝对绿差、平均水平绝对绿梯度。取母稿 x∈[458,486)、y∈[775,845)，按实绘矩阵投影，左上取上整、右下取下整，红大于 205 且绿大于 145 判为亮像素。

900 宽新供图木片更清晰，金线更连贯，但亮区 6596 像素，超过母稿的 5050，且右侧木节形状改变。交并比 0.6876 优于旧供图 0.5580，低于现用 0.9892。整屏 [12 项严格比较](structure.txt) 均失败，列为内部峰值、内部 P99、轮廓位移（不透明时空白）、是否通过。新供图 900 宽峰值 181、P99 34。不能替换现用页。下一步优先核对金脉两侧光晕边界和右侧木节位置，保留原批准稿作为结构基准，避免再拉伸整片木纹。

## 复验

~~~powershell
node tools/tree_scene/scripts/export-fidelity-bridge-study.mjs
flutter test --no-pub -r expanded --dart-define=TREE_BRIDGE_STUDY=true tools/tree_scene/fidelity_wide_rest_test.dart
node --test tools/tree_scene/scripts/export-fidelity-reference-candidate.test.mjs
~~~

脚本从 V148 独立工程读取原图，校验两份供图哈希，写入 build/qa/bridge-study。实绘在 build/qa/wide-rest 中以 registered、redrawn 标记。对每种宽度用原 audit-wide-rest.ps1 的 compare-fidelity-png.mjs 命令以两种后缀替换 scene，各自对比 base 和 transparent-base，原 248、2、1、1 阈值保持不变。两项 Flutter 检查验证图页接入及透明底轮廓，40 项导出回归通过。现用严格检查沿用 V149 的 19/25。正式入口和 V148 包不变，G1、A2 未过，双端真机待测。
