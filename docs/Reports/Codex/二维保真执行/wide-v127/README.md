# V127 独立包与近景误差复核

独立工程入口 main.dart 与当前 fidelity_review_app.dart 哈希一致，四张冠层页与 study126b 导出一致。flutter build apk --release --no-pub 后用 verify-wide-review.ps1 校验 52 项文件，包身份与哈希见 package127.json。正式入口未切换，Android、iPhone 真机待测。

联合回归命令在仓库根目录 PowerShell 执行，结果见 joint.txt，共 17 项通过。

~~~powershell
$tests='candidate_preview','current_review_safe_area','growth','live_preview','review_app','review_gestures','wide_chapters','wide_crown','visible_support','composition','twigs'|ForEach-Object {"tools/tree_scene/fidelity_${_}_test.dart"}
flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true @tests
~~~

复核 [V126 严格结果](../wide-v126/strict.txt) 对应的 build/qa/wide-rest 实绘。三宽透明底 scene 与 direct 重新解码 RGBA 全部一致。base 与 scene 分别关闭和开启高清页。对每个非末行末列像素取向右和向下的绿色通道有符号差，要求两图两端 alpha 均至少 248，且高清差绝对值至少 20。

宽度 | 强纹理对 | 明暗幅度增加超过4 | 减少超过4 | 有符号差变化峰值
---|---:|---:|---:|---:
360 | 636059 | 144787 | 4017 | 41
430 | 725744 | 167209 | 2679 | 42
900 | 495710 | 55063 | 73 | 26

如果两端相对关闭补绘的颜色误差均不超过 2，则两点明暗差的变化至多为 4。现有补绘无法同时原样保留这些增量并通过开关检查。计数覆盖整屏，不能全部归为叶脉，也不能证明新增细节符合参考。保留 19/25 和六项失败。下一步应在同一镜头上直接核对批准高清原稿与运行时构图，单独标出新增纹理是否沿着原画木纹和叶脉，继续保留现有负例和阈值。
