# V153 跨页木纹来源与双稿实绘

## 复现

1. 项目根目录运行 node tools/tree_scene/scripts/export-fidelity-bridge-study.mjs。保留默认高清页，另导出 guided、shared 等候选。
2. 分别以 --dart-define=TREE_BRIDGE_BOUNDARY=true 和 --dart-define=TREE_BRIDGE_STUDY=true 执行 flutter test tools/tree_scene/fidelity_wide_rest_test.dart。两轮各 2 项通过，Node 导出测试 43 项通过。
3. 对 build/qa/wide-rest 中三宽 DPR3 近景分别比较 base 与 shared，同底配对，用透明 base 作前景遮罩。compare-fidelity-png.mjs 参数沿用 --interior-alpha 248 --max-error 2 --p99-error 1 --max-contour-error 1。structure.txt 依次为图名、内部最大差、P99、轮廓差和结论。

## 撤页定位

先验证逐页重建与 guided 实际绘制一致。母稿窗口 (420,750,160,110) 内逐次撤一页，详见 boundary.json 后缀文件。360、430、900 宽撤掉 trunk-bridge 后，最大 RGB 差超过 32 的 19、47、674 点全部消失，峰值仍有 19、18、17。900 宽撤掉上干或下干仅分别消除 2、1 点，撤掉低右枝新增 19 点。保留原分区。32 只用于定位。

## 双稿结果

每通道取两张配准供图与默认高清页的中位数。实绘四格从左上按行依次为关闭补绘、默认高清、guided、shared。430 和 900 宽可见右下格金纹分叉附近比左下格更接近默认，宽屏木纹仍有软化，430 宽右侧托枝明显比周围细密，接点生硬。

三宽有底全屏超过 32 的点降到 0、0、4，内部最大差仍为 25、29、37。透明底为 25、29、38。六组均失败。metrics.txt 按宽度和模式记录母稿 x458–486、y775–845 内亮区像素数、与底图交并比、底图亮区绿色平均绝对误差及横向绿色平均绝对梯度。亮区取红大于 205 且绿大于 145。双稿交并比约 0.95–0.96，低于默认的 0.97–0.99。peaks.txt 记录峰值对应母稿坐标和底图、双稿、重绘颜色。pages.txt 列为模式、总像素、变色数、透明度变化数、最大通道差之和、峰值。

拒绝替换。下一步固定默认木纹与镜头，单独复核托枝根部的采样比例和遮挡，按三宽同位置比较接点两侧纹理及整屏。V149 的同区阈值冲突仍需保留记录。正式入口与 V148 包未动，G1、A2 未过，Android、iPhone 待测。
