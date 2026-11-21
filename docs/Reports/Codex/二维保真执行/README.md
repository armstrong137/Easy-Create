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

## 任务2素材初检（进行中）

[实测坐标及像素预算](素材准入初检.json)记录了两个独立框的原生尺寸、实际纸窗包络、内接文字范围、原像素alpha和实木端口。章/节框主体有效宽885/925像素，均满足180逻辑像素、DPR3的540像素预算。360宽视口按151.2逻辑像素布局，文字安全高分别约145.2/134.0；近景端口与纸窗变形后仍须复验。窗内分别有2568/6278个alpha=1像素；应制成真实开孔环网格，不能用整矩形透明贴图冒充完全空窗。枝基原图平截须由实体母枝遮住。

成熟母稿原生1254×1254。以430宽视口、DPR3及2倍阅读倍率计算，等效所需源宽为2580，原图近景仅约0.486纹素/物理像素。应先在实际阅读构图确定可见主干、根颈与枝牌接合的局部覆盖范围，再为这些范围补原生细节，并核对同位置、同光向与清晰度。不能用high采样通过代替素材近景像素预算。

共享木体先保持根颈—主干—粗肩连续，在真实叶缘与天然遮挡处划分前、中、后冠。已记录四个木肩实体定位点和三处负空间检查点；这些坐标不是自动裁切矩形或最终网格。隐藏木体稿与母稿虽同为1254²，根间`(850,1063)`处alpha却从0变为252，必须局部配准且只在隐藏遮罩内使用。暂未冻结 `art_layout.json`，不进入成长或集成。

## 近景补绘与实际开孔

主干根颈补绘候选已收录在源稿清单，原生尺寸为1122×1402。430宽、DPR3、两倍阅读倍率下，指定430×540母稿区域需要885×1112，像素预算充足。按指定矩形配准时，64×80采样的实体遮罩交并比为0.881，337个母稿实体采样点落入补绘透明区域。在记录的轴对齐搜索范围内，联合遮罩与颜色评分最佳的矩形仍有209个此类采样点，共同实体的平均RGB通道差为47.3。900宽、DPR3、两倍倍率下，同一区域需要1852×2326。该候选继续保留在素材准入阶段。 [配准初检](近景补绘配准初检.json)

`art_layout.json` 现含左右枝框的像素边界环、文字安全区及接合点。开孔从文字区中心沿四邻域追踪alpha<8的连通像素，保留内岛与凹口。扫描行包络会误切右框250个实体像素，实际边界环以有向面积核对连通区后，通过Chrome原生1:1透明裁切检查。左框515628个、右框525487个距窗缘至少两像素的采样点，裁切后alpha均为0。两图所有原alpha≥128像素的alpha均保持。 [三底截图](枝框开孔三底核查.png) [开孔实测](枝框开孔核查.json)

任务2下一步是按主干连续木纹和遮挡边界缩小补绘区，配准成功后做整树原位叠图，同时核对接合端的真实母枝遮挡。当前证据覆盖素材裁切和候选配准，Flutter环网格、整树分区与G1仍待验收。

## G1 资产包检查器

新增 `audit-fidelity-art.mjs`。从实际 PNG 读取并校验纹理页 SHA-256 与解码宽高，检查像素 UV、三角方向、层序、父端口及重心绑定。传入母稿路径时另核对实际母稿哈希。年轻页与成熟页共用坐标时校验尺寸与 alpha。纸窗在原位坐标内缩两像素后，逐三角计算交集，拒绝窗内仍有纹理几何的资产。窗口实际渲染继续由 Flutter 环网格探针独立检查。

```powershell
node --test tools/tree_scene/scripts/audit-fidelity-art.test.mjs
node tools/tree_scene/scripts/audit-fidelity-art.mjs <tree_art.json> <母稿.png>
```

真实章框的环状样件通过，六组单条件破坏均被拒绝。工具脚本合计 23 项通过。目前才建立验证工具。最终树资产包尚无完成版本，待补齐可见分区、实际端口、隐藏层和统一导出后再执行 G1 验收。

## G1 静态候选资产包

运行 `node tools/tree_scene/scripts/export-fidelity-static-candidate.mjs`，重生成真实母稿四层 PNG 与章、节环网格，再在 `build/qa/fidelity-execution-baseline/static-art-candidate/` 输出 schema 1 的 `tree_art.json` 和 `audit.json`。候选含六张纹理页、八个片区、四个实体母枝端口和四个纸窗绑定。母枝端口确实落在共享木体的实体像素，纸窗绑定取实际开孔轮廓四个方向的顶点，全部回到同一环网格三角。独立 CLI 使用实际成熟母稿路径复查通过。工具脚本合计 23 项通过。

树层原位使用互斥像素归属，分层位移反例仍不通过。此导出只冻结静态数据接口的候选，文字暂用同一组纸窗绑定验证格式，端口宽度仍是草稿。框角遮罩、独立承托、复核过的高清补绘和隐藏木质仍需纳入正式导出。六页总解码体积约 35.99 MiB，未做裁空与分页。当前包位于本地验收输出目录，未接入正式页面，也未通过 G1。

### Flutter 直接消费导出候选包

先运行 `node tools/tree_scene/scripts/export-fidelity-static-candidate.mjs`，再运行 `flutter test --no-pub --dart-define=TREE_FIDELITY_EXPORTED_CANDIDATE=true test/presentation/illustrated_art_asset_test.dart`。探针由同一清单读入六张 PNG、八个片区和四席绑点，每页解码一次。图层等大原位合成的 1254 × 1254 预乘 RGBA 与母稿零差分。四席全景 PNG 已输出到 `build/qa/fidelity-execution-baseline/static-art-candidate/`。

测试从实际文件注入读入器。当前加载器默认使用 rootBundle，正式资产打包与页面接入仍待验证。修改真实纹理的尺寸声明会停止加载，异常时释放已解码的页。正常释放后禁止再次绘制。两项 Flutter 测试及静态分析通过。

当前候选包的纸窗以四个绑点的四边形作验证，仍需接回完整纸面、文字、承托和高清分区。资产哈希由 Node 审计，Flutter 本轮实测校验解码尺寸。此处没有冻结正式 G1 基准。
