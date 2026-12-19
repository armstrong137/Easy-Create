# V146 整屏翻章折返

在独立应用实际组件中从第十章出发。430×839 逻辑视口，三倍导出 1290×2517。每组从左到右、从上到下依次为静止、换章零时刻、48、96、144 毫秒、反向零时刻，再每隔 64 毫秒取一张到 320 毫秒。最后黑格为空位。三组首帧与折返首帧都断言树体原点变化小于 0.01，且中途移动超过 1。并非设备录像。

|路径|首帧|折返首帧|起点对末帧|
|---|---:|---:|---:|
|标准框 10→9→10|11118|11118|0|
|窄框 10→9→10|3207|3207|0|
|标准框 10→11→10|1077541|1082558|0|

用 FFmpeg 解码 RGB24，逐像素统计任一通道绝对差超过 32 的数量。比较序号 0/1、4/5、0/10。此处用于定位瞬变，不替代严格画质检查。双章内章号即时改变，跨冠则从两章两节直接换成一章两节，返程反向突变。现有 readingOrigin 补间只约束树体，illustrated_art_asset.dart 的 placements 补偿把框保持在目标屏幕位置。下一步应在双章与冠层切换时对共用框的屏幕位置做补间，单独处理上章退场与回程。接枝、遮挡及点击轮廓必须取同帧位置，再按原采样复查并核对手势。

![跨冠](crown.png)
![标准](wide.png)
![窄框](slim.png)

八项联合回归通过。静态分析通过。原始帧输出在 build/qa/wide-app/turn-{wide,crown,slim}-{0..10}.png。

~~~powershell
$tests='composition','visible_support','wide_chapters','review_app','review_gestures','twigs','wide_crown','deep_reading'|ForEach-Object {"tools/tree_scene/fidelity_${_}_test.dart"};flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true --dart-define=EXPORT_TURNS=true @tests *> build/qa/reg146.log;Get-Content build/qa/reg146.log -Tail 4
~~~
