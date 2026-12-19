# V148 跨冠上章进退场

V147 仅补间共用三窗。上章立即消失，跨冠首帧有 375834 个像素任一 RGB 通道差超过 32，144 毫秒折返有 375259 个。现在记录上一实绘上章框和标题，退场期间只送入对应画片，不保留旧点击路径。回程从当帧框界展开，纸窗轮廓和标题按同一比例变换。静止字号不变。

[首版实绘](top.png) 收到右上角，导致小框浮在留白中，回程枝尖穿出树冠。改到框右侧中点后，小框在冠叶中收起。第二版仍按静止字号排字，缩小后出现省略号。最终版按静止版面排字，再与框一起缩放。

![完整跨冠和返回](full.png)

从左到右、从上到下为初始、去程零时刻、五张间隔 64 毫秒的采样、回程零时刻、五张间隔 64 毫秒的采样。右下黑格为空位。其他三组在去程 144 毫秒时反向，沿用 V146 采样。

![中途折返](crown.png)

视口 430×839，实绘 1290×2517。四组共 46 张截图。复验命令如下。

~~~powershell
$tests='composition','visible_support','wide_chapters','review_app','review_gestures','twigs','wide_crown','deep_reading'|ForEach-Object {"tools/tree_scene/fidelity_${_}_test.dart"};flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true --dart-define=EXPORT_TURNS=true @tests *> build/qa/reg148c.log;Get-Content build/qa/reg148c.log -Tail 4
~~~

原始帧位于 build/qa/wide-app/turn-{wide,slim,crown,full}-{序号}.png。以 FFmpeg 解码 RGB24，统计任一通道绝对差超过 32 的像素数。完整往返使用 0/1、6/7、0/12，其他组使用 0/1、4/5、0/10。

|路径|去程首帧|反向首帧|起点对末帧|
|---|---:|---:|---:|
|[标准框](wide.png)|11118|11118|0|
|[窄框](slim.png)|3207|3207|0|
|跨冠中途折返|20456|14307|0|
|跨冠完整往返|20456|2780|0|

两条跨冠路径共核对 66 个共用纸窗中心。先确认上章中心可点，再检查退场及完全收起时该点不命中，返程按缩放后纸窗中心核对命中。检查的是画布路径和预计框距，未逐帧打开编辑页验证业务 ID。抽样未见上下框交叠。回程长枝不再伸出树冠，微小框内仍有竖排标题。章号和枝条切换仍可见，需继续复核不同视口和实际播放。此处色差只衡量切换瞬间，严格画质仍沿用 V142 的 19/25。

八项联合回归和静态分析通过。独立包 v2 签名、52 项资源与 APK 哈希见 package148.json。正式入口未改，双端待测。
