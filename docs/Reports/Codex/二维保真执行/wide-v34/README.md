# 六区移叶与枝颈轨迹

运行 node tools/tree_scene/scripts/prepare-live-crowns.mjs --fresh，复用时省略 --fresh。四组各 125 个角度组合，成熟未配准负例应拒绝。随后自动执行 audit-fidelity-crown-removal.mjs。首次重建约 13.5 秒，复核缓存约 0.44 秒，均仅计图集准备。

middle.png、mature.png 每行依次为左中冠、后冠、右前冠。每列为局部母稿、移走活动叶、按着色器透明度缺额补绘、残缺标记。before.json 与 report.json 的 exposed 取原 alpha 至少 248、移叶后低于 128。missing 为补绘后仍低于 128 的像素，internal 排除半径 2 内靠近透空处。fix35.png 左旧右新。中龄后冠 10 和右前冠 27 均清零。此检查只覆盖各图集原生纹素中心，不能证明全部木体分离或任意形变无缝。

运行 flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true tools/tree_scene/fidelity_late_test.dart。live.json 记录八龄正负 8 度实绘，16 组 holes 为零。crown-bindings.json 为各自实际 UV 三角序号、索引、重心权重和源点。crown-tracks.json 每行是 tick、x、y，树龄为 tick/300。第 210 帧中龄端点与主干投影核对，第 300 帧成熟端点回到原稿，误差均小于 0.000001。

第 220 帧左中、后、右前两龄挂点分别相距约 127、182、282 母稿像素。91 帧内最小距离分别约 17、34、145。下一项需在中龄木轴与成熟枝颈间绘制连续承托，避免直接跳转。先复验右前冠的木轴、遮挡及叶面剪切，再复验三冠全段。继续保留 V33 挂点失败反例，不能将本次移叶数据作为整树验收。
