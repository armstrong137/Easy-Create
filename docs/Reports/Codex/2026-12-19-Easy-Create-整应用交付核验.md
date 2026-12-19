# Easy Create 整应用交付核验

2026-12-19 北京时间。应用提交 `a068f8a7`，版本 `1.0.0+1`。可试用范围是普通入口 Android 内测包、同版本 Web 和含 iOS Runner 的 Flutter 源码。第一份候选为 `00bd0885`，增加保存保护的中间候选为 `22686cc0`，随后统一三端图标。`860bd3ec` 复看录像时发现第二章断接，保留为回退。`e6d109c5` 修复断接。`1be2f4e2` 补上连续写作、标题冲突、存储故障保护和隐藏星球暂停。本版修复章牌和节牌展开时的水平切边。

## 直接使用

在项目中打开 `交付/Easy-Create-a068f8a7/交付总览.html`。页面提供试用入口、三个版本包、三段录像及验证资料。`SHA256.txt` 覆盖交付目录里的其他文件。证据压缩包只含指定的脚本、截图、测试与文档，未放入浏览器资料或书库。

在当前工作区可打开 [本机预览](http://127.0.0.1:18942)。服务只监听本机。若服务已关闭，先确认 build/web/index.html 存在。目录已被清理时将本版 Web 压缩包解到 build/web，然后在仓库根目录执行 `dart scripts/preview_delivery.dart`。使用同一浏览器、同一地址和端口。更换浏览器资料、域名或端口会切换到另一份本地书库。请保留原浏览器数据。文字保存在本地，没有云同步。速记语音识别使用系统服务，离线可用性和权限取决于设备，仍需实测。

1. 在首页点「Create Something」，输入作品名。点击作品星球进入大纲，在首页点星球下方的作品名可改名。
2. 用「＋章」「＋节」或双击左、右空白建立结构。左侧上下滑动翻章，右侧翻节。点章牌聚焦，双击改名，长按可查看本章灵感或剪枝。点击节牌进入小节。
3. 点右下角笔尖写速记，展开右上卷轴，按住卡片拖到章牌或节牌。进入小节点卡片写正文。连续输入每 2 秒、停笔 700 毫秒、失焦、切后台和退出均会尝试写入。返回前等待写入结束。
4. 写入失败保留当前输入。正文若遇到原卡被删除或另一页已改稿，可选择「另存到卷轴并返回」。从章或节放回是取消归属，卷轴内的永久删除不可恢复。
5. 试用后可重新打开作品核对正文与归属。正式材料请自行保留备份。Android 包为调试证书签名的 release 内测版，包名为 `com.easycreate.novel_app`。不应为解决签名冲突卸载已有创作数据的安装版本。

**异常中断有损失风险。** 编辑后用返回键离开，等写入成功再关页面。若显示「暂时无法打开本地书库」，请恢复存储权限并点「重新打开书库」。在独立测试页每隔约 430 毫秒输入一句，连续写九句后立刻终止该标签页，重新读回前五句。最后四句尚未写入。两秒是触发间隔，不能保证在磁盘异常或页面被强制终止时保存所有输入。

## 交付文件

本次交付物单独保存在项目的 `交付/Easy-Create-a068f8a7/`。原始核验目录为 `build/qa/delivery/`，执行 `flutter clean` 会清理 build。Web 目录为 `build/web/`，通过 HTTP(S) 提供静态资源，直接双击 index.html 无法完整运行。独立托管应保持 .wasm 为 application/wasm、.js 和 .mjs 为 JavaScript 类型。

|文件|用途|SHA-256|
|---|---|---|
|Easy-Create-a068f8a7.apk|Android 三种 ABI，198597383 字节|71BC5285995231165A210B344CC48DBC45FE0BD24763246C238945635DA8BB1F|
|Easy-Create-Web-a068f8a7.zip|可部署的 Web 根目录|F6BDC65EB4EE577901611BC523756B23232FB37AFA1F5E9ADC7359267537AAF7|
|Easy-Create-Source-a068f8a7.zip|同源 Flutter 工程，含 Android、iOS、Web 与必要素材|F73C99CB0577A53AA1D6F6EBA6D73455D69460A3ED6E1BA1F7F93FE69ED386EF|
|Easy-Create-Web-a068f8a7.mp4|普通 Web 实录，430×932，104.28 秒，含关闭重开前后两次录屏|CB7E633C58CF3C639BFFEFE9D37223656B4445BC1307259AF1064FD8C3F11249|
|Easy-Create-fixed-a068f8a7.mp4|固定机位全树，1088×1446，30 帧/秒，151 帧，画内时间与树龄|BCFB672ECC97D024B3AA30DEC976B1FBE2DF9AD8BD501071A7103E1ECFBCD7DC|
|Easy-Create-growth-a068f8a7.mp4|大纲组件实绘，430×932，20 帧/秒，530 帧，可选树龄字幕|BB9460B711AEEC04E68970E666DE96B31BE1FF162DFC257205D37FF3E5B3BD14|

源码包从固定提交导出，在独立目录离线解析依赖并构建以上 APK 与 Web。测试和交付脚本由原仓提供。iOS 标识为 `com.easycreate.novelApp`，已检查工程、Info.plist、麦克风和识别说明以及 19 个图标用途。需在有 Flutter、Xcode 和本机插件构建条件的 Mac 解压工程，执行 `flutter pub get` 和 `flutter build ios --release --no-codesign`。使用 Runner.xcworkspace 配置实际团队、证书和设备后再构建签名版。当前没有 IPA，没有进行商店发布。

## 审计与修复

|基线问题|处理和复核|
|---|---|
|早期高清图来自独立示例，正常作品沿用旧绘制。连续生长与阅读素材不同，不能靠复验包代表应用。|正常 lib/main.dart 的 OutlinePage 已默认加载同源二维树。使用真实作品、章、节和卡片 ID，绘制、拖放和点击共用当帧纸窗。素材失败保留备用绘制，退出取消后续解码。|
|网页释放着色器时连带释放共享画页，高清绘制可能异常退回。幼苗期压扁中龄图层造成主干碎线。|网页着色器使用独立图像句柄。幼苗依木轴展开宽度逐段显露。中龄托枝调整到主干，出生裁区限制在木脉附近。横屏操作放到左侧，竖屏抬高地线并保留树干到底部。|
|旧候选第二章下框与木干断开，原自动检查只测到牌面。|在 430×932 重现。地线抬升后，框侧接点从树坐标 y=1000 移到约 1193，原接枝近乎竖直。新版本沿下干移动起点，并将末端接入框底实木纹。透明实绘指定接合区域的连续露底列从 23 降至 0，正式 Web 实图见 branch-before-web.png 与 live-near-2.png。保留近景粗细和木纹衔接的视觉复审。|
|初始 Android 主清单缺回环权限，首页超时可能露出黑帧或旧星球。|补 INTERNET，用现有安全配置限制明文回环。静态替身等到当前星球就绪才撤下。书库加载、失败、空库分别显示，失败可重试。|
|旧编辑页可能覆盖新稿或撤销其他页面最新归属，标题先退出再保存，删除后可能显示假成功。|串行写最新正文，对比上次已存正文后写入。拖放、放回和永久删除验证归属，标题失败可留文重试，写入零行报告失败。用真实 SQLite 顺序模拟过期操作，另测磁盘重开。未声称跨浏览器实时协同。|
|浏览器退回内存库时可创建作品，刷新后消失。关闭本地存储会停在启动页。|先检查浏览器持久库与偏好存储，只有可持久保存才展示创作入口。两个故障分别验证拦截、未恢复时重试、恢复后原页重试、重新建书和刷新读回。|
|持续输入推迟保存，旧页面能覆盖他人刚改过的书名、章名与节名。|用 500 毫秒间隔输入复现六秒未写入。现保留停笔延时并设置两秒触发上限。SQL 同时校验原值，重复提交相同标题不报冲突。失败时可保留输入，放弃未保存节名可以退出。|
|首页隐藏时仍有机会启动动画，Web 逐次注册的视图工厂保留旧页面。|创建时传递显隐，页面就绪时再次同步，每个 iframe 直接回调绑定。连续三次开大纲，各观察 1.2 秒，星球请求帧回调增量均为零，返回后三次增量 273、286、271。|
|首节刚出现时，框和纸面被水平切断。初次修正又留下两段孤立横线。|从靠树一侧斜向显露，纸窗命中沿相同边界变化。保护已长成的托枝，把遮罩外框移离展开线，避免重复抗锯齿。四个席位用真实图页核对触控、过渡和残线。见 edge-red.log、edge-line-red.log、edge-isolated.log。|
|基线 368 项通过、11 项跳过、2 项失败。|移除全景和限框条件互斥的不可达旧遮罩。旧静态成熟备用图改由二维母稿原尺寸无损编码，保留原安全边和冠幅断言。正式树继续使用高清分层。历史严格差分 19/25 独立保留。|
|完成页面后发现三端仍保留 Flutter 默认图标。|使用内置 imagegen 生成银杏、钢笔和书页图标。原稿与完整提示词在 assets/source/branding，三端适配后的图标已核对尺寸、色型和入口。|

本次由 Codex 负责关键路径、代码集成和验收，多名同仓审查者并行核对首页与数据写入、真实样件和交付缺项。任务涉及项目上下文、跨模块状态及核心回归，未向 DeepSeek 派单，未采纳外部代码。

## 实证与可复验范围

- `edge-tests.log` 记录修复后全部 410 项通过。此前常规运行 395 项通过、11 项按导出开关跳过。开启导出候选和检查控件后这 11 项均执行。另有 `edge-trees.log` 7 项通过，素材工具 `node-safe.log` 125 项通过，`planet-safe.log` 1 项通过。两组脚本检查沿用上一轮记录，本轮只改章牌和节牌展开，未改素材工具与星球代码，彼此有交集，不累加。分析 lib 与 test 无错误和警告，既有测试 illustrated_art_plaque_aperture_test.dart 第 3 行有一项重复导入提示。
- `verify-a068f8a7.log` 记录 APK v2 签名、证书、包名、联网和录音权限、三种 ABI。解包与源码逐项核对 37 份高清资源、两款字体、三张卷轴和首页星球入口。检查三种着色器、Web SQLite、Worker、CanvasKit 及图标。预览目录 195 个文件与独立构建目录哈希一致。
- `accept-a068f8a7.log` 和 `accept-*.png` 来自普通 Web 版隔离 Chrome。新建「星野」，建章和节，速记，拖至第一节，编辑为「凌晨的森林里，星图的背面是故乡。第二稿」，返回、刷新、完全退出 Chrome，使用同一测试资料重新启动后打开同一作品、同一节和卡片，读取输入域并断言全文相等。未发现未捕获页面异常或资源错误。
- `upgrade-a068f8a7.log` 实读上一版 1be2f4e2 的隔离测试书库，原第一节全文和归属未变。`crash-a068f8a7.log` 记录独立标签页中断实测。`memory-a068f8a7.log`、`prefs-a068f8a7.log` 与同名截图记录存储异常和恢复，`planet-routes-a068f8a7.log` 记录三次隐藏与恢复。
- `assets-a068f8a7.log` 进一步枚举 Android、Web 实际打包的 assets 目录。还原中文路径编码后清单一致，全部 146 项与源码逐一比对 SHA-256 相同，共 146140177 字节。Flutter 引擎、编译的着色器和平台二进制另核。
- `test/presentation/fidelity_delivery_test.dart` 覆盖不同作品 ID、卡片挂章并回读、本章灵感编辑、小节进退、第一章至第十一章、十和十一章边界、双击改名、删章后回焦、20 次全景往返。临时库分别补至 30、100、1000 章，末章通过正式入口创建。首、中、末取样使用正式聚焦回调定位后长按实绘纸窗检验标题，邻章通过真实滑动验证。没有把回调定位当成滑动千次。
- `outline-viewport-*.png` 覆盖 360×800、430×932、900×1280、756×369，各自 DPR 1 与 3。录像由 Flutter 绘制器和组件测试时钟输出。固定镜头检视全树，阅读录像拼接逐次新增与缩放的实绘帧。字幕中的时间是播放时间，详细表在 `outline-film/frames.csv`。这两段录像用交付提交重采，不代表手机实录或实际帧率。正式 Web 操作另见 `live-a068f8a7.log` 对应的 2607 帧实录，按原速度拼接关闭前、重开后两次会话。另用「云山」实际创建双章再加一节，经 360、900、短横屏、430 宽往返，见 `pair-a068f8a7.log`。
- `check-a068f8a7.json` 保存 20 轮 Chrome 进作品、近景与全景往返、返回、刷新。早期更新目录时曾短暂出现站点图标 404，见 `reload.log`。改用完整固定目录后重新验证。每轮通过截图色区确认已显示树体，首、中、末另存截图。抽检脚本只在本机独立临时资料运行。它不替代人工审图。

## 画面和性能结论

首节展开可直接打开交付目录的 `birth-before.png` 与 `birth-after.png` 对照。检查第 62、65、69、97、249 和 521 帧，首节展开没有旧水平硬切，前一轮产生的两段悬空横线也已去除。对比 1be2f4e2 的 530 帧与本版，时间和树龄表一致。差异限于 14 次展开各 9 帧，其余 404 帧的 PNG 文件哈希相同，具体区间记录在 `edge-compare-a068f8a7.log`。固定全树短片保持同一哈希。正式 Web 已实测上划、下划和近远景，另有四视口各两种密度的实绘图。

固定全景与正视图的冠形、分叉、金纹和根幅较接近。对照《章节目枝直接承托效果图》，阅读近景章牌占比仍大，主干留白比参考少，幼树双章承托已加厚，保持原挂点和纸窗。宽屏木纹衔接仍可见，纸窗显露的最后阶段仍有渐变感。保留现有字号和命中范围，下一轮先审中龄到成熟的连续观感。用户尚未签收。尚无证据要求替换 Flutter 引擎或重做全套母稿。

桌面 Chrome 无头模式，430×932、DPR 1，使用独立测试资料。修复断接前的 `860bd3ec` 首次固定目录 20 轮的浏览器动画回调间隔 P95 范围 10–23 毫秒，单次最大 830 毫秒出现在第 2 轮，与其他复验并行。点击到首次检测出树体的时间中位约 970 毫秒，范围 921–3164 毫秒，检测包含固定 800 毫秒等待。浏览器进程组返回后工作集之和为 1086–1747 MiB，JS 堆采样 37.72–93.55 MiB。工作集含浏览器和共享内存，不能换算成 Flutter 独占内存或手机帧率。同版另起 20 轮，单次最大间隔 136 毫秒，P95 为 7–12 毫秒。结果见 `check-860bd3ec.json` 与 `solo-860bd3ec.json`。

此前 `e6d109c5` 重跑 20 轮，全程未见页面或资源错误。检测到树体的时间中位 998 毫秒，范围 925–1958 毫秒，包含固定等待与截屏。各轮回调间隔 P95 为 8–17 毫秒，最慢单次 332 毫秒。浏览器进程组工作集之和 1154–2117 MiB，JS 堆 32.22–86.63 MiB。前几轮与录像和渲染任务并发。仍有可感知的停顿风险，未通过手机长时性能验收。

本次提交 `a068f8a7` 从普通入口运行两组各 20 轮，均完成，无页面或资源错误。每轮都含至少 800 毫秒固定等待和截图检测，不能用作首帧计时。前段与 APK 构建、高清图采集及多组浏览器操作同时运行。并发时出现明显停顿，不能将这些数据当作手机性能。

|Chrome 操作|检测到树体中位及范围，毫秒|各轮回调间隔 P95 及最大单次，毫秒|浏览器进程组工作集，MiB|JS 堆，MiB|
|---|---|---|---|---|
|每次返回后刷新|980，935–3135|8–17，最长 675|826–1847|32.64–80.19|
|同一标签页连续进出，不刷新|1413.5，938–4108|8–21，最长 408|589–1378|39.15–77.48|

同页组见 `steady-a068f8a7.json`。每次返回只保留一个星球 iframe，实例序号未变，没有触发自愈重载。本版进程组工作集首末从 1163 到 961 MiB，上一版为 1204 到 1660 MiB，包含浏览器自身、图像缓存和共享内存。20 轮不能排除长时间内存增长，需在真机继续观察。

两组测试每轮先进入作品，切换全景、回近景，再返回书架。无刷新组有 20 轮处于同一页面会话中。测量环境的负载不同，两版本数字不能直接用于证明性能提升。

## 接手次序

1. 先核对 git status、git log、上面三个包和 SHA256-a068f8a7.txt。以 `a068f8a7` 为应用候选，仅用普通入口。保留原有 wide-v154 试验和数据库。需要重新构建时从目标提交的干净导出目录操作，避免改写正在预览的目录。构建成功后核对资源并整体更新预览。
2. 申请到设备后，先按本页五步复验输入、归属和重启，记录机型、系统、DPR、键盘与应用版本。Android 和 iPhone 分别做 10 分钟 profile，采集首屏、连续翻章、反复进退、后台恢复和峰值内存，记录语音授权、拒绝和离线行为。发现丢稿、白屏、卡死或误操作即阻止发布。
3. 对照固定机位和阅读实绘核对 G1/G2、A2，接着核对真实纸窗和触控的 G3/A3/A4，设备性能归 G4/A5。G5/A6 保留待验。视觉结果与实现、签名、设备和商店发布分别记账，任何新应用代码都要重出同一版本的包和证据。

## 复跑命令

在仓库根目录的 PowerShell 7 中运行。干净仓库先执行 `flutter pub get` 以及 `npm ci --prefix tools/tree_scene`。浏览器脚本在证据包内的 build/qa/delivery 目录，按同名相对路径提取，需已安装 Chrome 与项目所用的 Playwright。使用本机已有 Flutter SDK 和 Android SDK，脚本仅在环回地址复验 Web。端口在运行时直接复用。若缺少旧导出的静态候选，先按原保真计划恢复 build/qa/fidelity-execution-baseline/static-art-candidate，保留原始目录。

```powershell
$env:ANDROID_HOME = 'C:\src\android-sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:JAVA_HOME = 'C:\Program Files\Microsoft\jdk-21.0.13.21-hotspot'
dart analyze lib test
flutter test --no-pub --timeout 2m -r expanded --dart-define=TREE_FIDELITY_EXPORTED_CANDIDATE=true --dart-define=TREE_FIDELITY_CAPTURE_CONTROLS=true
flutter test --no-pub --timeout 4m -r expanded --dart-define=CAPTURE_FIXED_GROWTH=true --dart-define=CAPTURE_DELIVERY=true --dart-define=CAPTURE_GROWTH=true test/presentation/fidelity_delivery_test.dart
flutter test --no-pub -r expanded --dart-define=WIDE_CHAPTERS=true --dart-define=OPEN_ROOT_STUDY=true test/presentation/fidelity_delivery_test.dart test/presentation/fidelity_loading_test.dart tools/tree_scene/fidelity_review_gestures_test.dart tools/tree_scene/fidelity_wide_chapters_test.dart tools/tree_scene/fidelity_visible_support_test.dart tools/tree_scene/fidelity_sapling_test.dart tools/tree_scene/fidelity_twigs_test.dart
npm test --prefix tools/tree_scene
node --test test/presentation/planet_scene_visibility.test.mjs
./scripts/verify_app_delivery.ps1 -Id a068f8a7 -Directory "交付/Easy-Create-a068f8a7"
dart scripts/preview_delivery.dart
```

浏览器测试在另一终端执行 `node build/qa/delivery/accept-a068f8a7.mjs`。从该次输出首行取得自动创建的临时测试目录，仅把该目录当参数交给 `node build/qa/delivery/check-a068f8a7.mjs`。不要使用日常浏览器资料。完整实录和四种视口分别运行同目录的 `live-a068f8a7.mjs` 与 `pair-a068f8a7.mjs`。重新构建使用 `flutter pub get`、`flutter build apk --release --no-pub -t lib/main.dart` 和 `flutter build web --release --no-pub --no-web-resources-cdn -t lib/main.dart`，版本号变化时同步更新文件名与校验命令。

另用 `node build/qa/delivery/steady-a068f8a7.mjs <本次隔离资料目录>` 跑无刷新往返。存储、异常中断和渲染复验分别用 `node build/qa/delivery/storage-retry.mjs a068f8a7 18942 memory`、同命令末项换成 `prefs`、`node build/qa/delivery/typing-crash.mjs a068f8a7 18942`、`node build/qa/delivery/planet-routes.mjs a068f8a7 18942`。这些脚本自行建立临时资料。中断实测只终止自行创建的测试标签页。升级检查将旧候选 `accept` 脚本生成的隔离目录交给 `upgrade-a068f8a7.mjs`。证据包排除所有浏览器资料和数据库。
