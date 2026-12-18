# V32 整树与阅读复审

本轮对当前独立入口作整体复审。G1 和 A2 保持未通过。历史失败轮次不重置，正式入口不切换。双端真机未测。

## 复现

使用 V32 暂存工程及已校验的 29 个资源。此次只修改测试采集，未重建运行包。仓库根目录执行以下命令。

```powershell
flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=EXPORT_FRAMES=true tools/tree_scene/fidelity_review_app_test.dart
ffmpeg -framerate 30 -i build/qa/wide-app/film/age-%03d.png -c:v libx264 -crf 15 -pix_fmt yuv420p -movflags +faststart growth.mp4
ffmpeg -framerate 125/4 -i build/qa/wide-app/film/zoom-%03d.png -c:v libx264 -crf 15 -pix_fmt yuv420p -movflags +faststart zoom.mp4
```

- growth.mp4 为 BookGrowthPainter 固定 1088×1446 全景。151 张不同 PNG，帧号除以 150 为树龄，除以 30 为秒。0、63、150 帧对应空书、0.42 中龄和成熟，时间为 0、2.1、5 秒。末帧多显示一个帧周期。该采样不包含数据库触发的时间补间。
- four-10-0.png 为成熟示例书第十章静止近景，430×839，DPR3。zoom.mp4 为同一本书第三十章改名后点击全景，从组件读取当帧镜头、标签和真实接枝并重绘，430×839，DPR2。11 帧从 0 到 320 毫秒，间隔 32 毫秒。两片编码频率均不代表设备帧率。
- age.json、zoom.json 记录原帧时间和哈希。changed 统计相邻帧绿色通道差超过 20 的像素，top、bottom 取绿色通道低于 150 的范围，left、right 只查 y 大于 1250 的部分。这些辅助数据不代替透明底测量。sha256.json 核对本目录的图、片和逐帧数据。

## 逐项结论与实施顺序

1. compare.png 依次为批准正视、候选成熟、批准承托、候选第十章。roots.png 左参考右候选。成熟宽冠和根部交叠接近参考。根间细碎土和侧向阴影仍较弱，幼苗的阴影复用了成熟根形，尚无逐根贴合证据。先从同一画布分别取幼苗、中龄、成熟根趾的透明底截面，逐列检查地面接触和悬空区域，保留 V32 的根底稳定性测试。
2. 参考五阶段成长分镜对照 ages33.png。幼苗完整，但中龄枝层疏，低右枝明显偏细。late33.png 为第 105 至 112 帧的连续局部，树龄 0.700 至 0.747。新冠在主干上形成一团竖向密叶，再向两侧展开。fidelity_late.dart 的 _pose 把新冠各行收向中龄木体，draw 将整个 outer 画在旧木体之前。现有最小面积、冠幅和地线测试无法排除这个视觉缺陷。
3. 下一轮先核查 art_layout.json 的成熟可见分区。把新冠着生点分别对应到已有中龄肩枝，检查是否有可单独展开且不带重复木皮的叶簇、后冠和完整遮挡下木体。缺层时先补同源资产，再改映射。先复验分层原位、遮挡顺序和第 105 至 112 帧，再跑完整 151 帧。不得用整树透明度交叉淡化或更改时长掩盖叶团。
4. 章框满足既有阅读预算，但在手机遮住主干和侧枝。批准图的托枝更长。先在固定框宽、字号、安全区、两章两节命中条件下量测左右余量，空间不足时提交新镜头预算对照，不静默缩字。zoom33.png 的抽帧显示第三十章缩回全景时标题仍随框移动。尚缺多章位双向切换和设备端评审。
