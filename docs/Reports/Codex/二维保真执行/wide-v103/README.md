# V103 双章近景缩回原冠

![上排计划宽度，下排窄框对照。左至右为缩放进度 0、20%、40%、60%、80%、100%](zoom.png)

[原横向过渡](../wide-v100/zoom.png) 在第二格出现大面积淡叶。V103 只调整成熟双章阅读中木干近景与母稿的交接，从冠顶中轴向外扩展，半径覆盖到最远底角，交接宽度取 104 母稿像素。保留原来的预乘合成与 65% 恢复终点。未参与树龄动画。

在项目根目录使用 V102 同组素材执行

    flutter test --no-pub -r expanded --dart-define=OPEN_TRUNK_STUDY=true tools/tree_scene/fidelity_composition_test.dart

Windows Flutter 430×839 DPR1，每种布局 21 帧，各核对四个纸窗中心与近景回调。zoom.json 的 false 为计划宽度，true 为窄框。按全图 alpha 40 至 210 统计进度 5% 至 60% 的十二帧，窄框由 before103.json 的 229773 降至 170057，20% 由 37137 降至 20393。计划宽度本次累计 149244，未采旧值。统计包含正常叶缘、阴影、文字等，不能单独判定视觉质量。四视口两种宽度全景对照零差。第 2 格右侧叶缘仍发淡，需检查连续播放时的枝叶交接和宽屏采样。

独立包 build/qa/fidelity-execution-baseline/wide-rest-review/G1-wide-v103.apk 沿用 V102 示例书。左侧下滑至第 10 章，左上从高清切到木干，再按一次为窄框。各点全景、返回章节，观察冠缘。包签名及资源见 package103.json。40 项回归与独立构图测试通过。正式入口未切换，G1、A2 未过，双端真机待测。
