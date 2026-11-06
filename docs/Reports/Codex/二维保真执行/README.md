# 魔树二维保真执行：输入冻结与桌面同源探针

2026-11-06，执行计划任务0与任务1桌面子项完成。Android、iPhone各项缺少外部条件；G1—G5尚未通过，A2保持未通过。

## 实测证据

- [冻结基线](baseline.json)登记源码起点、原有未提交工作、源图哈希及实际服务构建。构建 `8b84797-g0-fit-fixed` 在新Chrome上下文使用指定输出目录，阻止Service Worker，响应无缓存；实际加载的入口和两个PNG字节哈希一致。中文路径在Flutter Web输出中有URL编码，首轮校验只比较未编码路径，误报为来源不一致；复核保留原始错误并验证实际响应字节。
- 采集器先等待HTML启动封面移除，再检查稳定帧和实体像素。负例捕获旧启动封面“画面一致”的伪通过，以及OverflowBox继承视口最小尺寸把成熟方形图纵向拉伸；等比布局修正后，430×932全景中实体包络为约385×381。
- [原图直显](浏览器-原图.png)、[high网格](浏览器-网格-high.png)、[medium网格](浏览器-网格-medium.png)来自同一透明PNG、同一构建与DPR1全景。`medium`时Chrome网格p99差为32，批准参考为40；`high`时两图网格最大误差1、p99为0。此结论限定于测得的CanvasKit路径，不把一个滤镜参数泛化为所有设备的最佳设置。
- [UV偏移反例](浏览器-UV偏移反例.png)与当前生产树皮色彩矩阵均被检测为不同输出。第四模式只把真实生产滤镜用在同源网格上，不代表旧正式整树绘制或旧几何。
- [36组桌面对照](fidelity_result.json)覆盖两源、三背景、三缩放档与DPR1/3。选择 `high`；每组比较RawImage、drawImageRect和恒等网格。批准图的不透明内部按原比例显示矩形扣除一个邻域边缘后比较，保留全图差异与热图；子像素裁切边不混作源图内部色差。所有组达到内部/实际合成最大≤2、p99≤1。完整原始截图保存在 `build/qa/fidelity-browser-high-matrix-01/`，可按所列命令重新生成；本目录保留四张代表原始截图和全部指标。
- 有底截图不能测树的alpha轮廓。Windows无界面渲染另以实际透明母稿测1:1、半尺寸与2倍：`high`三档预乘颜色与alpha均完全一致，半尺寸[轮廓审计](透明轮廓对照/result.json)距离0。`medium`半尺寸真实alpha差只有1；原始128硬阈值边界报告15像素，量化等价复核后1像素，且大范围近不透明内部p99仍为2，因此未用作选择路径。比较器保留原始和量化复核两种距离，不能掩盖真实位移。

## 复现

```powershell
flutter test --no-pub test/presentation/illustrated_art_fidelity_test.dart
node --test tools/tree_scene/scripts/compare-fidelity-png.test.mjs
flutter build web --release --no-pub --no-web-resources-cdn --target tools/tree_scene/fidelity_preview.dart --dart-define=TREE_FIDELITY_BUILD=8b84797-g0-fit-fixed --output build/tree-fidelity-fit-fixed
node tools/tree_scene/scripts/capture-fidelity-probe.mjs build/tree-fidelity-fit-fixed build/qa/fidelity-browser-high-matrix-02 --high --build-id=8b84797-g0-fit-fixed
```

若已保有原始采集目录，可加`--verify-only`仅按原截图哈希重算颜色对照，原始`result.json`不覆盖。用`--quick --both-filters`对照两种采样并拍摄反例；该命令包含有意失败的`medium`画质组，按输出报告解释退出状态。

任务2可开始：先筛素材、核对单件框的阅读像素预算，再在原生画布分区。G1先用`high`同源采样对照，不允许引用本报告代替静态整树验收。探针的三张诊断源图暂列pubspec；正式集成时移除不需进产品包的原图声明。未修改大纲页或用户数据库。
