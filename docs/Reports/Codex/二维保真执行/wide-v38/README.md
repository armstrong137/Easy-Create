# 后冠展宽与旧枝显露

独立 LateGrowth 将原稿 y≤300 的木轴横向进度改为与上升同步，300 至 500 线性回到原主干进度。最初试到 900 时左中冠有差异的中心窗口从 12 个增至 30 个，未保留这一范围。

运行 flutter test --no-pub -r expanded --dart-define=CROWN_JOINTS=true tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_live_outline_test.dart tools/tree_scene/fidelity_review_gestures_test.dart tools/tree_scene/fidelity_reading_probe_test.dart。输出 build/qa/late/joints。before 为修改前。固定 V37 的三组原稿坐标及时间，不重新追踪最近点。

每张图从上至下为中龄、成熟、以中龄点居中的完整合成、同位置去除中龄 wood 的合成。前两行各自居中。visible.json 每行依次为帧号、中心 9×9 和全窗 96×96 内预乘 RGBA 任一通道差至少 8 的像素数、全窗最大差。差异表示旧层仍有贡献，不能直接判定为缺陷。采用离线网格，不含实时风动着色器。

![原后冠](before/rear-crown-fixed.png)
![新后冠](rear-crown-fixed.png)
![左中冠](left-middle-crown-fixed.png)
![右前冠](right-front-crown-fixed.png)
![整树](strip.png)

后冠第 235 帧中心差异从 49 降至 8，第 241 帧从 0 增至 4。两侧各 49 个时刻的 visible.json 与修改前哈希相同。右前冠第 287 帧仍有 33 个中心像素显露，第 293 帧全窗最大差 2。整树早期仍可见中央集中冒冠，下一步复核 210 至 235 帧的冠簇独立展开。未更新 V32 包或正式页。
