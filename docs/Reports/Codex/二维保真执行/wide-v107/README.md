# V107 根颈与前根高清补绘

![左为三段木干原版，右为四处根盘补绘](core.png)

[第一版缺少中央根颈](first107.png) · [左根肩、右根肩、中央前根的原倍率对照](joins.png)

原阅读层有左右侧根和根颈贴图，但 root-neck-detail 仅覆盖 (435,1025) 起 210 方形，中央前根下部没有相应高清页。原根颈导出使用局部亮度残差，不能只按 PNG 尺寸判断细节。

以 mature-reference-cutout-v1 原尺寸直绘 248 方形输入，按左根肩 (260,928)、右根肩 (570,945)、根颈 (411,926)、前根 (418,1100) 定位。内置 image_gen 补绘四张 1254 方形原图，分别为 mature-open-west、east、neck、front 的 v1。清单已登记输入和提示词，图及提示词 SHA256 核对通过。每单位约 5.06 源像素，覆盖 900 宽 DPR3 两倍近景的 4.963 需求。四图若同时解码，RGBA 约增加 24 MiB。

    flutter test --no-pub -r expanded --dart-define=OPEN_ROOT_STUDY=true tools/tree_scene/fidelity_composition_test.dart

复用三段木干的 srcATop 合成。纵向在母稿 974 至 1318 范围内渐入退出。母稿 (248,908) 起 576×456 区域按最大倍率实绘为 2859×2264，全部 alpha 零差，1320 行起至采样区底部 RGBA 零差。四个局部样点各自的 60 像素方窗均有颜色改变。默认、木干、中央、三段、根盘共五组构图通过，静态分析通过。

补绘后金纹更亮，细根与碎石细节改变，外侧根趾和接片过渡仍偏软。结果只供独立视觉复核，未更新 V106 包及正式应用。G1、A2 未过，Android、iPhone 真机待测。
