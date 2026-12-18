# V91 直接导出木纹增量与跨页遮挡

[430 宽第十章交叠区实绘](board91.png) 从左到右为母稿、V88、未恢复遮挡、恢复遮挡。取三倍图 (772,1398) 起 300×260。粗细木纹变化细微，前景节枝仍可见一段突兀的接头。保留 V88 复验包，未改正式入口。

    node tools/tree_scene/scripts/export-fidelity-full-uv.mjs build/qa/direct-grain --direct-grain
    node --test tools/tree_scene/scripts/export-fidelity-reference-candidate.test.mjs
    flutter test --no-pub -r expanded --dart-define=TREE_DIRECT_GRAIN=true tools/tree_scene/fidelity_wide_rest_test.dart

沿用 V88 复验工程。六张页直接使用木纹亮度增量，四张使用根颈及下干逐通道增量，编码为最小透明覆盖率的独立页。十张原高清页逐字节不变，增量没有超出原页覆盖范围。coverage.json 记录原页及增量非透明像素数和增量 alpha 总和。

原本前页已遮挡后页，改用半透明增量后，后页木纹重新透出。unmasked-peaks.json 中 360 宽最差点在两页重叠处，430 和 900 在三页重叠处。现从前到后按原透过率除以增量页透过率修正后页覆盖，非重叠区不变。三宽有底峰值由 26、28、32 降到 18、18、17。peaks.json 中手机峰值在左肩 (458,523) 附近，平板在右肩 (668,586)。下一步分别核对两肩木纹及明暗台阶，保留跨页回归。

27 项 Node 测试、2 项 Flutter 测试及静态分析通过。零增量六组逐像素一致，真实增量未改变 alpha，40 个增量倍率切换峰值均不超过 2。相对原补绘差向量均方根比 1.012–1.047，余弦相似度 0.976–0.996。按 V90 相同严格比较器参数，360、430、900 宽有底内部最大值/P99 为 18/9、18/10、17/13，透明为 19/10、19/10、18/14。六组均未达标，透明轮廓位移零。不能据此宣布 G1 或 A2 通过，真机待测。
