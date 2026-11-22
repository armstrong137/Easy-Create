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

### 静态候选纹理页裁空

导出器对后冠、共享木体、中冠、前冠各自扫描 alpha，仅裁去全透明外沿。每页 UV 从裁片左上开始，原位顶点仍位于母稿坐标，四个实体端口按更新后的共享域三角重新计算。Flutter 对整数坐标、恒等 UV、标准四边形索引的页直接原位无滤镜合成。

树面四页的解码体积从 25,160,256 降至 6,666,484 字节，包含章框和节框的六页合计 19,247,460 字节，约 18.36 MiB。1254 × 1254 的 Flutter 原位合成继续与母稿零差分。尺寸负例及静态分析均通过。当前账面体积只覆盖这个静态候选包，尚不含高倍图集、承托和后续发育页，也未测运行时内存。

### 静态候选包完整纸面

统一导出增加一张羊皮纸页及四个实际开孔纸面网格。纸面三角沿枝框真实窗沿生成，复用一张纹理页；纸面和框共用母枝端口，纸面先绘。审计器拒绝错误纸层、层序或端口。Flutter 直接读取同一包后，四席的中央样点均实际显示多个纸面色值，树体单独原位合成仍与母稿零差分。

候选包现有七页、十二个片区，账面解码 25,537,104 字节，约 24.35 MiB。两项 Flutter 测试、两份 Dart 文件静态分析及 23 项工具测试通过。图中右上旧枝框截边仍可见，统一资产包尚未加入已经在独立探针核对的框角裁边、承托和文字，正式 G1 及真机仍待验收。

![Flutter资产包纸面审查](Flutter资产包纸面审查.png)

### 资产包框角和承托

导出器把原枝框角、左章与右下节独立承托编入统一清单。承托按实体端口变换，右下节根端渐隐在源页中预制，Flutter 对承托使用完整纸窗反区裁切。框边采用经验证的曲线裁切。专用探针与候选包共用框角路径解析。包内现有九页、十四个片区、四个实体端口和四席。

从真实包加载并直接绘制的缩览与前版有 1,865 个差分像素。四个纸窗中央采样均无变化，目视确认右上节牌的矩形截边消失。分层母稿仍能零差分重合。独立资产审计、三个 Flutter 实渲测试、静态分析和 23 项工具测试通过。文字和高倍细节仍需从独立探针纳入同一候选包，尚未达到正式 G1 或真机验收条件。

![Flutter资产包枝牌接合](Flutter资产包枝牌接合.png)

### 候选包文字绑点实渲

Flutter 从每席实际纹理三角和重心坐标复算文字布局区域，调用端提供章、节名，画布使用项目文楷分字纵排。文字沿纸面网格的真实窗沿剪裁。原位 1254 × 1254 对照中，两章两节分别增加 306、328、319、341 个差分像素，全部落在各自纸窗内。保持同一母稿和枝牌，开关文字不会改变任何窗外像素。

两项候选资产集成测试和静态分析通过。图片用于静态全景，字号随当前构图计算。阅读态仍须在统一包中按真实视口验收 18 逻辑像素门槛，尚未接入产品编辑及动态标题。

### 静态候选包 Web 实渲

在项目根目录依次执行：

```powershell
node tools/tree_scene/scripts/export-fidelity-static-candidate.mjs
flutter build web --release --no-pub --no-web-resources-cdn --target tools/tree_scene/fidelity_candidate_preview.dart --output build/tree-fidelity-candidate
node tools/tree_scene/scripts/capture-fidelity-candidate-web.mjs
```

采集脚本把九张纹理页和清单复制到独立 Web 构建的资源目录。预览从 Flutter 的 rootBundle 解码，使用与桌面测试相同的绘制器。实际 HTTP 响应的资产 SHA-256 与登记值逐一核对。Windows Chrome 在 360 × 800、430 × 932 和 900 × 1280 的视口均采集了 DPR 3 全景。原尺寸截图和带哈希的报告在 `build/qa/fidelity-execution-baseline/candidate-web/`。

复现时 CanvasKit 在首个纸窗绘制后随着色器释放共享纸纹图像句柄，第二个纸窗创建着色器时异常。CanvasKit 路径为着色器传入单独克隆的句柄，继续共享像素并使用高质量采样。采集需等完整根冠范围稳定，启动页和空画布不能记为出图。两项 Flutter 候选包集成测试和静态分析通过。

这组全景涵盖四块枝牌和文字。Android 和 iPhone 真机仍待验证。

### 原位树体同镜头差分

Windows Flutter 候选包集成测试生成母稿直绘和分层绘制的两套透明图。两者共用当前矩形绘制的采样设置、场景中心和变换。360 × 800、430 × 932、900 × 1280 均以 DPR 3 采集 1 倍全景及 2 倍居中近景。六组不透明内部最大通道误差和 p99 均为 0，轮廓最大偏移仅在 360 宽全景为 1 物理像素，其余为 0。360 宽 2 倍热图没有连续的拼缝差异。全图最大通道误差为 127，记录在原始报告中，由不透明内部阈值之外的像素产生。原生 1:1 仍完全相等。

```powershell
flutter test --no-pub --dart-define=TREE_FIDELITY_EXPORTED_CANDIDATE=true test/presentation/illustrated_art_asset_test.dart
$d = 'build/qa/fidelity-execution-baseline/static-art-candidate/同镜头差分'
foreach ($w in 360, 430, 900) {
  foreach ($z in 1, 2) {
    $ref = "$d/$w-$z-母稿.png"
    node tools/tree_scene/scripts/compare-fidelity-png.mjs $ref "$d/$w-$z-候选.png" --foreground-mask $ref --out "$d/$w-$z" --max-error 2 --p99-error 1 --max-contour-error 1
    if ($LASTEXITCODE -ne 0) { throw "树体差分失败 $w/$z" }
  }
}
```

该测量覆盖基础树体，不含四席阅读构图或高倍新增细节。直接用候选四席网格的纸窗外接高度换算，360 宽的 2 倍投影仅得到章纸窗 110.5、节纸窗 105.5 逻辑像素，低于 120 的目标。章框外接宽约 118.5，阅读态目标是 151.2。下一步应将阅读态框纸和文字同帧重排，并复查承托挂点、上下安全区和 18 逻辑像素字号；整树上限仍为 2 倍。G1 和 A2 继续待验收。

### 统一候选包的两席阅读实渲

在同一个候选包上，以 2 倍树体镜头绘制下方章、节两席。两框围绕真实框侧承托端点等比调整，遇到视口边界时平移并从固定的母枝根端重新计算承托变换。纸窗、框角遮罩和文字使用同一帧坐标。360 宽两框各 151.2 逻辑像素，章纸窗外接高度约 141、节约 128，文字设为 19 逻辑像素。三个视口均通过框宽、纸窗高度、上下 64 逻辑像素留白和两框不重叠检查。

用同节 Web 全景构建命令后，运行 `node tools/tree_scene/scripts/capture-fidelity-candidate-web.mjs --reading`。Windows Chrome 三种视口均生成 DPR 3 阅读截图；复查 360 宽时可见两组中文及承托。随后全景三张截图的 SHA-256 与上一版一致。截图和 `reading-report.json` 在 `build/qa/fidelity-execution-baseline/candidate-web/`。近景主树仍使用当前静态候选纹理；已试验的高清树身分区尚待纳入同一包。该样件验证下方两席，其他阅读位置和 Android、iPhone 仍待验证。

### 候选包近景冠根细节

正常导出调用十四区补绘探针的 `--asset` 路径，将固定在母稿坐标的 2580 × 2580 细节增量裁为 17 页。清单登记场景范围、页尺寸和 SHA-256，资产审计阻止基础网格引用近景页。普通全景只解码原有九页。近景额外纹理的 RGBA 解码账面体积约 11.34 MiB，尚未测量合成层和设备峰值。

Flutter 在绘制枝牌前对树体着色，采用保留目标透明度的混合。近景开关对照共用渲染层和采样设置。360、430、900 宽三组分别有 839,212、1,129,896 和 4,118,484 个像素发生颜色变化，最大通道差分别为 11、8、13，三组 alpha 差分皆为 0。透明对照图由候选集成测试输出至 `static-art-candidate/实渲阅读-*.png` 与 `static-art-candidate/实渲阅读未补绘-*.png`。

当前细节页的输出密度按 430 宽、DPR 3、2 倍投影取样。900 宽同倍率的等效需求为 5400 像素，相对本包仍放大约 2.09 倍。宽屏覆盖和源稿实际纹素密度须继续复核，G1 与 A2 仍待验收。

Windows Chrome 重新采集了三组阅读截图，并验证实际响应了基础包与全部额外页。三组全景复跑只请求基础包，截图哈希与上一版本相同。430 宽近景检查了冠根、两块纸窗和承托接合。

### 900 宽原生采样与根颈补绘筛选

`node tools/tree_scene/scripts/probe-fidelity-static-detail.mjs --sample-audit` 在 900 × 1280、DPR 3、2 倍阅读镜头下复跑补绘探针，输出 `build/qa/fidelity-execution-baseline/flutter-scene/宽屏原生采样审计.json`。报告从实际 PNG 读取尺寸和 SHA-256，按每个源区的母稿矩形计算需求。14 区中 13 区达到原生尺寸预算。根颈源为 1560 × 1008，实际需要 1637 × 1060。

在探针中，以区域加权后任一 RGB 通道的细节贡献至少 1 作为统计口径。有 4,169,945 个屏幕像素仅来自尺寸达标区，834,310 个同时由达标区和根颈贡献，289,748 个仅由根颈贡献。最后一组像素的屏幕外接范围为 `[718,2291,2308,3303)`。这个结果说明相邻源区在图纸上覆盖根颈，按实际像素匹配和遮罩后仍留下缺口。900 宽统一候选的 2580 像素导出也仍低于 5400 像素投影需求。

以现有根颈 PNG 为参考生成三个新候选。共同实体 RGB 差与 alpha 掩码交并比均基于 128 × 128 采样，按指定矩形直接配准到现有根颈源。分块按左右各 52% 取样，左块的 245 像素透明边不计为有效宽度。

| 候选 | 实际有效宽高 | 所需宽高 | 掩码交并比 | 共同实体 RGB 平均通道差 | 筛选结果 |
| --- | --- | --- | --- | --- | --- |
| 整块 | 1561 × 1008 | 1637 × 1060 | 0.9982 | 17.09 | 尺寸不足 |
| 左块 | 883 × 1394 | 851 × 1060 | 0.9573 | 62.19 | 尺寸够，配准待修 |
| 右块 | 1092 × 1440 | 851 × 1060 | 0.9299 | 62.93 | 尺寸够，配准待修 |

生成文件保留于本地 Codex 生成目录 `01a1abf3-7b1d-7ec3-95ac-cdae601ad28a`。按表顺序，文件名分别为 `exec-1615fa73-0756-4fbf-b7dc-e36a71bc6461.png`、`exec-4dc13ce7-ffa2-4e3c-a3b1-58c1e9ed4f74.png`、`exec-44714aa0-5758-45e7-a93f-289367295b60.png`。三个候选均未进入统一资产包。下一轮优先在根拱与已有侧根交界定位细节缺口，用独立的内部区域配准并核对孔洞阴影，然后按宽屏投影重做分区与解码预算。G1 及真机继续待验收。

### 宽屏近景纹理分档

统一导出增加 5400 × 5400 场景坐标下的宽屏档。导出分四块处理，保留 16 像素计算余量，裁掉余量后输出 60 张纹理页。两档均引用现有十四区源稿，因此根颈原生尺寸仍有缺口。预览按实际物理视口宽选择档位，超过 1290 物理像素的阅读态使用宽屏档。普通全景只请求基础九页。Chrome 采集逐个核对实际请求页、资产哈希和纹理档位。

宽屏档附加解码账面体积约 45.11 MiB，与基础九页合计约 70.45 MiB。当前会解码该档全部页面，尚需按可见区域加载及实机测峰值。360、430、900 宽三组 Flutter 近景补绘开关对照保持 alpha 差分为 0。此项解决导出尺度，根颈源稿、运行成本及双端真机仍待验收。

### 阅读纹理按视口解码

预览和绘制共用阅读镜头。加载时将视口反投影回母稿坐标，给滤镜采样留一个母稿像素的余量，只解码与该范围相交的补绘页。视口尺寸变化时，预览按新尺寸重新加载；若旧加载仍在进行，完成时释放旧资源。默认全景继续读取基础九页。

| DPR 3 阅读视口 | 额外解码页 | 补绘页 RGBA 体积 | 加上基础页 |
| --- | ---: | ---: | ---: |
| 360 × 800 | 15 | 11.12 MiB | 36.45 MiB |
| 430 × 932 | 15 | 11.12 MiB | 36.45 MiB |
| 900 × 1280 | 41 | 33.00 MiB | 58.34 MiB |
| 900 × 1600 | 47 | 38.82 MiB | 64.15 MiB |

900 × 1280 的 Flutter 透明实渲与全量宽屏档相比，RGBA 逐像素相等。表中体积按已解码页的尺寸计算，未计设备峰值、合成层和视口切换期间可能重叠的资源。根颈源纹素和 Android、iPhone 验收仍未完成。

Windows Chrome 的三张阅读截图和三张全景截图哈希均与上一版一致。900 宽在同一浏览器页面由 1280 改高至 1600 后，重新请求的 47 张补绘页及基础页哈希全部吻合。网络请求记录在 `reading-report.json`。

### 根颈左右补绘的局部配准

把左右候选各划为六个重叠片区，以旧根颈纹理为配准参考。分别搜索平移和横纵比例，用 24 × 24 采样拟合并以 64 × 64 复核。此次试接筛选采用遮罩交并比至少 0.97、共同实体平均 RGB 通道差不高于 30、有效原生尺寸达标且取样框完全落在文件内。五个片区满足筛选条件，最低有效大小为 573 × 613 或 622 × 576，各区预算为 477 × 445。

五区接入同一 900 宽、DPR 3 整树审计后，根颈独有且密度不足的补绘像素从 289,748 降至 222,501，减少 23.2%。这些数字按经母稿透明度、光色和边缘筛选后至少贡献 1 个 RGB 通道等级计算。仍有缺口分布在原来的根颈范围。候选只在审计模式加载，尚无整套美术准入，因此当前运行包继续采用原有源稿。

```powershell
$dir = 'build/qa/fidelity-execution-baseline/flutter-scene'
$g = 'C:/Users/Armstrong/.codex/generated_images/01a1abf3-7b1d-7ec3-95ac-cdae601ad28a'
$fit = "$dir/根颈补绘局部配准.json"
New-Item -ItemType Directory -Force $dir | Out-Null
node tools/tree_scene/scripts/audit-root-collar-registration.mjs "$g/exec-4dc13ce7-ffa2-4e3c-a3b1-58c1e9ed4f74.png" "$g/exec-44714aa0-5758-45e7-a93f-289367295b60.png" | Set-Content -Encoding utf8 $fit
node tools/tree_scene/scripts/probe-fidelity-static-detail.mjs --sample-audit --registration $fit
```

试接结果写入 `宽屏原生采样审计-根颈试接.json`。错误候选 SHA-256 的负例会终止试接。下一步用剩余像素的位置掩码选择更窄的补绘范围并进行整图视觉复查。

### 根颈剩余缺口的位置

采样审计同时输出 `*-缺口.png`。粉色像素标记仍只由低密度源提供细节的位置，坐标起点为 JSON 中的 `underBudgetBounds`。解码 PNG 后逐像素核查，原始与五区试接分别有 289,748 和 222,501 个粉色像素，均与报告总数一致。

五区试接后，母稿坐标内最高三格均在右侧根颈。三格合计 92,800 像素，占剩余缺口约 41.7%。优先补绘的完整窄带为 `[720,922,95,246]`，900 宽的原生预算为 410 × 1060。原图精确取样参考为 `build/qa/fidelity-execution-baseline/flutter-scene/根颈右带-源坐标取样.png`。局部配准入口支持第三张窄带候选，按三个重叠高度区分别复核。

用 `node tools/tree_scene/scripts/audit-root-collar-registration.mjs --reference-strip <输出PNG>` 从原源稿复原 390 × 1008 的取样参考。将这个低密度参考作为第三个候选跑试接时，三个子区全部被筛除，剩余缺口仍为 222,501 像素。

右带 ImageGen 候选已归档为 `assets/source/magic_tree/fidelity_v1/raw/mature-root-right-strip-candidate-v1.png`，原生 780 × 2017，SHA-256 为 `837d842085ca508bfa184ee344381480eeb3eb48222e0841bd944a67b3babd84`。生成使用 390 × 1008 的原始裁区作为图像参考，要求保持坐标、透明孔洞、遮挡和光向，只补木纹，输出有效宽度至少 500、高度至少 1292。该 PNG 仍为审计候选。

把归档 PNG 作为配准命令的第三个位置参数。取样框完全位于源图内时，三个高度段各有 764 × 847 个有效像素，对应预算 410 × 445，共同实体 RGB 平均差 12.68 至 13.77。重复 900 宽审计，根颈独有低密度贡献降至 168,724，比五区试接再减少 53,777。独立结果和缺口图使用 `宽屏原生采样审计-根颈试接-右带` 文件名前缀。还需补足余下缺口并实渲整体，G1 待验收。

### 四条根颈窄带的试接与整树对照

以同样的参考提取方法生成左起第 0、1、2 条窄带，补齐此前的第 3 条右带。新增三张 ImageGen 源均为 780 × 2017，要求保持各自 390 × 1008 参考裁区的原轮廓、孔洞、遮挡和明暗，只补细木纹。源稿为 `assets/source/magic_tree/fidelity_v1/raw/mature-root-strip-{0,1,2}-candidate-v1.png`，其 SHA-256 分别为 `bab74e7ac623e332c61446c3654d7864124bc69a65fc1c63376c4a39270aa511`、`9cbede1a1b996b46a60ce8b7c9c326b5940e180e5b3c06e1f4bc3621c7ca1107`、`7a0fa97d92249e478398ff5962a51dd0967504c13a08e7691c87e12b6bb6e522`。

新增九个局部取样段通过尺寸、掩码和色差筛选。已有片区与四带合用，剩余低密度独有像素从 168,724 降至 101,753。使用 `--sample-audit --scene-proof --registration <配准JSON>` 输出同镜头透明整树图。900 宽的试接与原始补绘整树相比，963,574 个像素发生颜色变化，全部落在根颈矩形内，alpha 差分为零。报告及整树图使用 `宽屏原生采样审计-根颈试接-多窄带` 前缀。

复跑前三个参考时，给 `--reference-strip <输出PNG>` 补上列号 0、1、2。配准命令前三个参数与之前相同，随后按顺序追加三张新窄带。将生成的配准 JSON 传给 `export-fidelity-static-candidate.mjs --registration <配准JSON>`，可导出独立的 `static-art-candidate-registered` QA 资产包。接着用 `capture-fidelity-candidate-web.mjs --registered --reading` 实渲试接阅读态，用 `capture-fidelity-candidate-web.mjs --registered` 实渲全景。输出目录为 `candidate-web-registered`。

Windows Chrome 同一 Flutter 预览从独立试接资源包成功采集三档 DPR 3。360、430、900 宽分别有 117,246、171,038、706,062 个阅读像素变化，最大 RGB 通道差为 10、8、12，差异全部在根颈及其采样边界内。三档全景截图的 SHA-256 与之前的基础候选相同。测试仍为两席阅读构图，剩余缺口、G1 美术整体准入及实体手机尚未通过。

### 根颈余量归因与低频色差校正

对 101,753 个低密度独有像素逐一回溯同位置的高密度页：60,447 个受母稿色差限制，36,826 个受边缘羽化限制，4,480 个高频信号不足。所有位置至少有一个通过透明度门槛的高密度采样。计数按每个像素影响最大的限制归类，不把同一个像素重复加入多项。

对配准后的完整片区用 96 × 96 共同实体采样估计 RGB 中位差。估计与验证取不同采样点，仅当验证平均每通道误差至少降低 1 个 8 位等级时接受，校正量限制在每通道 ±12。通过校正的低频颜色只用于计算补绘匹配权重，最终颜色仍取母稿加原有高频差。宽屏四块导出与镜头裁剪使用同一套估计输入。四个片区触发校正，低密度独有像素从 101,753 减到 95,538。校正后仍有 56,538 个受色差限制、34,520 个受羽化限制、4,480 个高频信号不足。

重新导出的独立 QA 包通过三档 Chrome 阅读实渲。与未试接的基础候选相比，360、430、900 宽的颜色差仍局限于根颈和两像素采样余量，最大 RGB 通道差为 12、8、13。资产包 86 页及 14 个片区通过现有资产审计。

左右半幅源现已随四张窄带一起归档。以下命令从仓库直接复算配准报告，不依赖 Codex 生成目录：

```powershell
$a = 'assets/source/magic_tree/fidelity_v1/raw'
$d = 'build/qa/fidelity-execution-baseline/flutter-scene'
New-Item -ItemType Directory -Force $d | Out-Null
$files = @("$a/mature-root-left-half-candidate-v1.png", "$a/mature-root-right-half-candidate-v1.png", "$a/mature-root-right-strip-candidate-v1.png", "$a/mature-root-strip-0-candidate-v1.png", "$a/mature-root-strip-1-candidate-v1.png", "$a/mature-root-strip-2-candidate-v1.png")
node tools/tree_scene/scripts/audit-root-collar-registration.mjs @files | Set-Content -Encoding utf8 "$d/根颈补绘局部配准-仓库复跑.json"
node tools/tree_scene/scripts/probe-fidelity-static-detail.mjs --sample-audit --scene-proof --registration "$d/根颈补绘局部配准-仓库复跑.json"
```

![Flutter资产包文字绑点](Flutter资产包文字绑点.png)
