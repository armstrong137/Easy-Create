# V147 跨冠纸窗移动与命中

V146 截图显示章框和节框瞬移。首次只在阅读组件内补间，指标完全未变。原因是按四席业务 ID 创建的键会销毁整个阅读组件。现将键移到手势层，同时清除旧落指记录，保留画面状态。跨冠取最近实绘纸窗中心，320 毫秒内沿镜头相同曲线过渡。接点、框体和点击路径一起移动。仅在存在独立阅读树体原点时触发。

![跨冠折返](crown.png)

与 V146 同规格，430×839 三倍导出。每组从左至右、从上到下为初始、换章首帧、48、96、144 毫秒、反向首帧和五个间隔 64 毫秒的回程样本。尾部黑格为空。按任一 RGB 通道绝对差超过 32 统计。

|路径|首帧|反向首帧|起点对末帧|
|---|---:|---:|---:|
|[标准框](wide.png)|11118|11118|0|
|[窄框](slim.png)|3207|3207|0|
|跨冠|375834|375259|0|

双章内部两组数字与 V146 一致。跨冠上章框仍瞬时消失和重现，枝条切换明显。下一步需独立保留退场上章的绘制数据，避免保留旧点击归属，并补测完全进入第十一章后返回的框体重叠。

原始截图在 build/qa/wide-app/turn-{wide,crown,slim}-{0..10}.png。八项联合回归通过，跨冠 10 帧按端点与时间独立计算三个中心，30 次画布 hitTest 命中，未验证每次命中具体业务 ID。四文件静态分析、独立包 v2 签名及 52 项资源核验通过。严格画质沿用 V142 的 19/25，真机待测。

~~~powershell
$tests='composition','visible_support','wide_chapters','review_app','review_gestures','twigs','wide_crown','deep_reading'|ForEach-Object {"tools/tree_scene/fidelity_${_}_test.dart"};flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true --dart-define=EXPORT_TURNS=true @tests *> build/qa/reg147b.log;Get-Content build/qa/reg147b.log -Tail 4
~~~
