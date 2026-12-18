# V58 双章翻页安全区

旧实现以目标章定位牌面，以补间中的相机定位树体，两者差值将框推到屏幕外。现在高清双章的框、纸窗和点击路径按同一帧相机排版，母枝仍使用章节地址。单章深层镜头沿用原定位。双章判断放在单章借用上框之后，确保首章换排零进度仍与之前像素相同。

[第五章回到第四章起点](pan-0.png) / [半程](pan-4.png) / [终点](pan-8.png)。DPR1，430×932。观察到树体移动，纸窗稳定。图片由桌面直接绘制，未加操作栏与选中态。

[修改前](v58before.json) 在第 2 至 10 章之间双向翻动，每段含端点等间距取 9 帧，三种视口共 432 帧，360、430、900 宽分别 63、70、0 帧越界。最大越界 25.76、31.94、0 逻辑像素。[修复后](pan.json) 同范围并增加第 11 章回滑到第 10 章，459 帧均符合左右边界及上下 64 留边，1836 次纸窗中心命中。未涵盖进入深层单章的所有镜头和设备安全区。地线导致的高位接枝长距离补偿未改。

执行 flutter test --no-pub --dart-define=WIDE_CHAPTERS=true -r expanded tools/tree_scene/fidelity_review_app_test.dart tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_twigs_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_wide_rest_test.dart tools/tree_scene/fidelity_live_outline_test.dart。6 项通过。静态分析无问题。

沿用 V57 独立复验工程和已核验资源，更新 illustrated_art_asset.dart 后重新构建。文件 build/qa/fidelity-execution-baseline/wide-rest-review/G1-wide-v58.apk，[签名及清单核对结果](check58.json)。沿用复验调试签名和内存数据。未切换正式入口，G1、A2 未过，Android、iPhone 待测。
