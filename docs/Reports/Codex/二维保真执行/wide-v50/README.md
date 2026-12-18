# V50 下节牌框尾

查看 [修改前](../wide-v49/wood-review.png) 与 [修改后](wood-review.png) 第二行右缘。两列分别关闭和开启补绘。下节牌旧斜向遮罩留下尖亮框尾。保留下缘裁切，在框层内沿木轴追加渐入，树龄 .9 到 1 按成熟挂点交接进度启用。[幼树](wide-age-0.18.png) 保持原遮罩，[成熟树](wide-age-1.0.png) 仍有框体偏锐、接合略虚的问题。

第九、十章 430×932 DPR3 按相机反投影读取母稿 x=588、610，y=1120 到 1136 整数行。关闭补绘四牌与裸树的预乘红值最大正差，接头 128 降至 1，框侧保持 247。投影后母稿 alpha 253，按内部 248 检查。测试的 64 和 160 是局部退化报警线，不替代同源或批准参考验收。

执行 flutter test --no-pub -r expanded tools/tree_scene/fidelity_wide_rest_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart。两项通过，[同源对照](report.json) 零差。跨龄测试核对纸窗位置，不能证明全部接合外观。另跑资产、分层和开孔三份测试，3 项通过，10 项跳过。未更新安装包。主干颗粒、半透明接合、双端实机仍待验证。
