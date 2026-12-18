# V105 宽屏三段木纹

![左原接片，右三段补绘](core.png)

![原始倍率采样，上中接缝、中下接缝、根颈过渡各一行](joins.png)

原木干 mature-open-trunk-v1 以 Flutter 原尺寸直绘 (135,0) 和 (96,980) 起的两个 620 方形区域。两次独立 image_gen 补绘分别生成 mature-open-high-v1 和 mature-open-low-v1，原生各 1254 方形，图及提示词哈希已核对。每单位约 5.11 源像素，覆盖 900 宽 DPR3 两倍镜头所需的 4.963。原图仍承担外缘和接片端部，不能推断全树均达标。

    flutter test --no-pub -r expanded --dart-define=OPEN_STEM_STUDY=true tools/tree_scene/fidelity_composition_test.dart

三张局部图按原坐标采样，先上下后中央。保留原始透明度，在重叠区域渐退。初版覆盖到下段根颈，纹理突然变软。现将补绘限制在母稿 y=384 至 962，给原上段和根颈接片留出交接区。按宽屏最大密度渲染 384×640 母稿区域，1906×3177 像素 alpha 全同。接缝主金纹连贯，苔藓亮度、树皮刻纹和细分叉仍有改变。外缘向较软原纹理的过渡仍需整树审查。

默认、OPEN_TRUNK_STUDY、OPEN_CORE_STUDY 和本次三段构图均通过。V103 缩放图和 V104 中央对照图哈希未变。两种框宽四视口全景零差。仅独立试绘，未加入 V103 安装包或正式入口。G1、A2 未过，双端真机待测。
