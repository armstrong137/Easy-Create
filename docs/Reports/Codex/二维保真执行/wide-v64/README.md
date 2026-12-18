# V64 双肩、主干衔接与右下枝

[原尺寸对照](wood-review.png) 上三行保留四牌，左关右开补绘。下四行是同一镜头裸树，左侧母稿，右侧高清页合成。可见左肩树皮和叶片纹理增强，右肩只露出一部分，主干金纹周围仍有颗粒，右下枝保留斜向细纹。整体未批准。

## 复跑和对照

1. 保留 V63 的 tree_soil.json、九页纹理及三视口的 source-detail 实绘。运行 ./tools/tree_scene/scripts/stage-fidelity-live-outline.ps1 -WideChapters。标准清单及原始供体不变，高清两肩另存新页，与主干衔接和右下枝一起启用双侧取样，仅原主干沿用沟槽配准。逐页核对尺寸和每个透明度字节，均与旧版相同。alpha64.json 记录可见 RGB 变化计数，仅四页非零。
2. node --test tools/tree_scene/scripts/export-fidelity-reference-candidate.test.mjs 共 17 项通过。./tools/tree_scene/scripts/audit-wide-rest.ps1 中 Flutter 实绘通过，19 组严格比较通过 13 组，脚本返回 1。六组近景仍未通过，最大误差 27 至 30，内部 P99 为 15 至 16，阈值仍为 2 和 1。修正右下枝取样越界后单跑 flutter test --no-pub -r expanded tools/tree_scene/fidelity_wide_rest_test.dart 通过，新增截取区域完整性断言。
3. 对三倍密度裸树的 master 与 source-detail，母稿 alpha 至少 248 的像素按 RGB 最大绝对差统计。按矩阵反投影像素中心，矩形重叠只记一次。before.json 与 measure64.json 中超过 16 级的像素数，360 宽 23388 → 10959，430 宽 34327 → 16154，900 宽 93702 → 51217。此项是诊断，不代替带牌严格比较。
4. gradient64.json 按母稿横坐标索引，依次为母稿、旧版、新版。430 宽三倍密度，四个 320×240 窗口分别以 (380,520)、(640,530)、(505,802)、(650,786) 的投影最近像素为中心。母稿中心及右邻 alpha 至少 248，沿横纵各距五个设备像素取两点，两端 alpha 至少 248 且绿色差绝对值至少 24 时统计方向。四处反向数依次由 169、120、437、474 降到 17、29、56、115。横向相邻绿色差绝对值均值较旧版降低，仍高于母稿。窗口可能含叶片、重叠区域，不能代表单张供体的全部质量。
5. 独立包签名、纹理哈希见 check64.json。正式页未切换，G1、A2 未过，双端待测。下一步分离高清页底色二次采样误差与供体细纹贡献，继续核对原始边缘和暗部。
