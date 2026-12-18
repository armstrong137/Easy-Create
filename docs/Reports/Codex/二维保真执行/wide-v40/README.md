# 三处活动叶随各自枝颈展开

独立六冠预览中，成熟图集的后冠、左中冠和右前冠分别在树龄 .70–.79、.72–.84 和 .75–.91 伸展。沿轴与横向分开恢复，叶簇外沿用母稿。图集第四列按原始覆盖缺额补绘。

先运行下列命令同步素材和配置。旧预览缓存缺少 sapling_sections.json 的 rootDrop，会在进入预览时报错。

    ./tools/tree_scene/scripts/stage-live-canopy.ps1
    flutter test --no-pub -r expanded --dart-define=LIVE_CROWN=true tools/tree_scene/fidelity_late_test.dart tools/tree_scene/fidelity_live_preview_test.dart

![两组同帧对照](fold.png)

每两行一组，上为原网格，下为无风展叶。横向依次为 216、222、228、234 和 240、252、270、273 帧。截取母稿上方 1088×960。fold.json 的列为帧号、无风变更像素、三种风角下原 alpha≥248 而结果低于 128 的累计像素数。成熟图集三角度为 (a,-a,a/2)，a 取 0、-8、8 度。24 次抽测无此类孔洞，273 帧无风恢复原图。live.json 为原有风动回归，未叠加展叶。

中央冒冠仍明显。活动叶仅覆盖三个局部区，补绘层本身有叶丛，且按原稿 alpha 补全轮廓。下一步需分离外缘叶和枝后遮挡区，分别核对真实木质覆盖与应当透空的叶缘，避免用整个母稿轮廓约束尚未展开的叶尖。未接正式页或 V32 包。
