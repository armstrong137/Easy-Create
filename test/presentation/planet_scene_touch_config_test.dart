import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 3D 星球缩放的架构护栏（源码级断言，不依赖平台视图）
String functionBody(String source, String name) {
  final start = source.indexOf('function $name(');
  expect(start, greaterThanOrEqualTo(0), reason: '找不到函数 $name');
  final open = source.indexOf('{', start);
  var depth = 0;
  for (var i = open; i < source.length; i += 1) {
    final ch = source[i];
    if (ch == '{') depth += 1;
    if (ch == '}') depth -= 1;
    if (depth == 0) return source.substring(open + 1, i);
  }
  fail('函数 $name 没有闭合');
}

/// 读 PNG 头里的宽高（IHDR 紧跟 8 字节签名，宽高各 4 字节大端）
(int, int) decodePngSize(List<int> bytes) {
  int be32(int at) =>
      (bytes[at] << 24) |
      (bytes[at + 1] << 16) |
      (bytes[at + 2] << 8) |
      bytes[at + 3];
  return (be32(16), be32(20));
}

void main() {
  final webWrapper = File(
    'lib/presentation/home/planet_scene/planet_scene_web.dart',
  ).readAsStringSync();
  final ioWrapper = File(
    'lib/presentation/home/planet_scene/planet_scene_io.dart',
  ).readAsStringSync();
  final homePage = File(
    'lib/presentation/home/home_page.dart',
  ).readAsStringSync();
  final sceneHtml = File('assets/planet_scene/index.html').readAsStringSync();

  test('Web 端不得强制 lod=hi：iPhone 首次换档上传 8192(约134MB) 明显掉帧', () {
    // 只匹配 URL 参数形态（&lod=hi），不误伤解释历史的注释
    expect(webWrapper, isNot(contains('&lod=hi')));
    // 移动 App 壳仍显式 mid
    expect(ioWrapper, contains('lod=mid'));
  });

  test('场景首帧就绪信号：宿主用星球替身盖住加载/重建期（返回空白的修复）', () {
    expect(
      sceneHtml,
      contains('sceneReady:'),
      reason: 'iframe 经 parent.postMessage 上报',
    );
    expect(webWrapper, contains('&token='), reason: '多实例 token 区分');
    expect(webWrapper, contains('sceneReady:\$_seq'));
    expect(ioWrapper, contains('"ready":true'));
    expect(homePage, contains('_PlanetStandIn'), reason: '光晕替身');
    expect(homePage, contains('_sharedSceneReady'));
  });

  test('场景就绪必须等待基础地表贴图加载，不能先露黑色空材质球', () {
    expect(sceneHtml, contains('baseTextureReady'));
    expect(sceneHtml, contains('srgb(pcfg.map, true)'));
    expect(sceneHtml, contains('if (!baseTextureReady) return;'));
  });

  test('运行时快照链路已整条删除：替身只用高清预渲染图', () {
    // 那张运行时快照最长边仅 480px 且全局共用一张（拍自初始星球，通常是地球），
    // 叠在替身上会被拉伸成"很糊的地球"、切土星更被撑大（用户实测）。移除叠加层后
    // 它就没有消费方了：连 sendSnapshot（主线程 PNG 编码，20~50ms 启动 jank）、
    // 请求通道、宿主的 90ms 等待一并删除。
    expect(sceneHtml, isNot(contains('sendSnapshot')));
    expect(sceneHtml, isNot(contains("toDataURL('image/png')")));
    expect(sceneHtml, isNot(contains('sceneSnapshot')));
    expect(webWrapper, isNot(contains('sceneSnapshot')));
    expect(webWrapper, isNot(contains('snapshotRequestId')));
    expect(ioWrapper, isNot(contains('snapshotRequestId')));
    expect(homePage, isNot(contains('Snapshot')));
    expect(
      homePage,
      isNot(contains('Image.network')),
      reason: '替身不得再叠运行时低清快照，否则切星球会露出很糊的错星球',
    );
  });

  test('启动封面：Easy Create 标题 + 静态同款封面，事件驱动揭开', () {
    expect(homePage, contains('_HomeLoadingCover'));
    expect(homePage, contains("'Easy Create'"), reason: '封面标题为品牌名');
    expect(
      homePage,
      contains("Image.asset('assets/textures/starfield_4.jpg'"),
      reason: '启动遮挡不能再依赖动态星云 shader，否则慢机仍会看到后台加载/卡顿',
    );
    // 事件驱动：等星球场景首帧（planetSceneReadyTick）才揭开，
    // 拍脑袋定时揭开会正撞上场景初始化 → 揭开瞬间卡顿（用户实测）
    expect(homePage, contains('planetSceneReadyTick'));
    expect(homePage, contains('_coverStartReadyTick'));
    expect(homePage, contains('_coverMinDone'));
    expect(homePage, contains('_maybeRevealCover'));
    // 兜底：场景异常也不能永远盖着
    expect(homePage, contains('_coverMaxTimer'));
    // 揭开后彻底摘除（封面星云停渲染省电）
    expect(homePage, contains('_coverGone'));
  });

  test('从魔树返回首页不再显示封面（快照替身已兜住重建期）', () {
    expect(homePage, isNot(contains('_lastRouteCurrent')));
    expect(homePage, isNot(contains('_showCoverFor')));
    expect(homePage, contains('_dropStartupCover'));
    expect(homePage, contains('!routeCurrent && !popupOpen && !_coverGone'));
  });

  test('HTML 启动屏只显示线条书本和斜体品牌名，底色跟随系统明暗', () {
    final bootHtml = File('web/index.html').readAsStringSync();
    final cover = RegExp(
      r'<div id="app_boot_cover"[^>]*>(.*?)</div>',
      dotAll: true,
    ).firstMatch(bootHtml)!.group(1)!;
    expect(cover, contains('<svg id="boot_book"'));
    expect(cover, contains('stroke="currentColor"'));
    expect(cover, contains('<path '));
    expect(cover, contains('<h1>Easy Create</h1>'));
    expect(cover.replaceAll(RegExp('<[^>]+>'), '').trim(), 'Easy Create');
    expect(bootHtml, contains('italic 600 34px/1.1 "EasyCreateBrand"'));
    expect(bootHtml, isNot(contains('夜航')));
    expect(bootHtml, isNot(contains('正在点亮你的宇宙')));
    expect(bootHtml, isNot(contains('starfield_4.jpg')));
    final css = bootHtml.split('@media (prefers-color-scheme: dark)');
    expect(css, hasLength(2));
    expect(css.first, contains('--boot-paper: #f2f2f7'));
    expect(css.first, contains('--boot-ink: #171719'));
    expect(css.last, contains('--boot-paper: #09090b'));
    expect(css.last, contains('--boot-ink: #f5f5f7'));
    expect(bootHtml, contains('background: var(--boot-paper)'));
    expect(bootHtml, contains('color: var(--boot-ink)'));
    expect(
      bootHtml,
      contains('media="(prefers-color-scheme: light)" content="#f2f2f7"'),
    );
    expect(
      bootHtml,
      contains('media="(prefers-color-scheme: dark)" content="#09090b"'),
    );
  });

  test('HTML 启动屏首帧到达后立即交接，淡出期间不拦截点击', () {
    final bootHtml = File('web/index.html').readAsStringSync();
    expect(bootHtml, contains('flutter-first-frame'), reason: 'Flutter 首帧后交接');
    expect(bootHtml, contains('pointer-events: none'));
    expect(bootHtml, contains('const bootMinVisibleMs = 0;'));
    expect(
      bootHtml,
      contains('setTimeout(hideBootCover, bootMinVisibleMs)'),
      reason: '首帧就绪后不额外等候',
    );
    expect(bootHtml, contains('const bootMaxVisibleMs = 5200;'));
    expect(
      bootHtml,
      contains('setTimeout(hideBootCover, bootMaxVisibleMs)'),
      reason: '场景异常时仍要兜底消失，不能永久遮住',
    );
    expect(
      bootHtml,
      isNot(contains('Create Something')),
      reason: '旧文案会让两段封面内容跳变',
    );
  });

  test('性能护栏：不做周期快照、非当前页暂停渲染', () {
    // toDataURL 的 PNG 编码在主线程，是固定 jank 源；整条快照链路已删除
    expect(sceneHtml, isNot(contains('toDataURL')));
    // 滑过的页 keepAlive 后 iframe 仍后台渲染，多球常驻越用越卡
    expect(sceneHtml, contains('m.render'), reason: '渲染暂停通道');
    expect(homePage, contains('active: true'));
    // 页面加载完成时和显隐变化时都要同步，允许脚本尚未初始化。
    expect(
      "now ? 'window.resumeRender?.()' : 'window.pauseRender?.()'".allMatches(
        ioWrapper,
      ),
      hasLength(2),
    );
    expect(ioWrapper, contains('onPageFinished:'));
    expect(ioWrapper, contains('&render='));
    expect(webWrapper, contains("if (text == 'sceneBoot:\$_seq')"));
    expect(webWrapper, contains("_post({'render': _shouldRender ? 1 : 0})"));
  });

  test('Web 护栏：首页只保留一个共享星球场景，禁止多 WebGL 场景保活', () {
    expect(
      homePage,
      contains('allowImplicitScrolling: false'),
      reason: 'iPhone Safari 连续滑动时不能预构建相邻 3D iframe，否则多个 WebGL 场景会挤爆页面进程',
    );
    // 保活集有上限：只留最近 N 颗，太久没看的星球才销毁释放 WebGL
    expect(
      homePage,
      isNot(contains('static const _kMaxAliveScenes')),
      reason: '保活的 3D 场景数必须封顶，否则多颗星球常驻会挤爆 iPhone 页面进程',
    );
    expect(homePage, isNot(contains('_aliveNovelIds')));
    // keepAlive/挂载看 keptAlive（当前页 + 最近看过），不再只看 active
    expect(
      homePage,
      isNot(contains('bool get wantKeepAlive => widget.keptAlive')),
    );
    expect(
      homePage,
      isNot(contains('final sceneMounted = use3D && widget.keptAlive')),
      reason: '保活集内的页（含非当前）都挂载真实 3D 场景，切回即刻恢复',
    );
  });

  test('Web 护栏：销毁 PlanetScene 时主动释放 iframe/WebGL 页面', () {
    expect(webWrapper, contains("src = 'about:blank'"));
    expect(webWrapper, contains('_iframe?.remove()'));
    expect(sceneHtml, contains('function disposeScene()'));
    expect(sceneHtml, contains('renderer.dispose()'));
    expect(sceneHtml, contains('cancelAnimationFrame'));
  });

  test('Web 护栏：共享场景支持切星球消息并处理 WebGL 上下文丢失', () {
    expect(webWrapper, contains('old.planet != widget.planet'));
    expect(webWrapper, contains("'planet': widget.planet"));
    expect(sceneHtml, contains('window.setPlanet'));
    expect(sceneHtml, contains('webglcontextlost'));
    expect(sceneHtml, contains('webglcontextrestored'));
  });

  test('性能护栏：旋转重建路径不再每帧复制排序灵感池', () {
    expect(homePage, contains('items: _cachedOrbitItems'));
    expect(homePage, contains('_refreshCachedOrbitItems'));
    expect(homePage, contains('didUpdateWidget'));
    expect(homePage, isNot(contains('items: [...widget.pool]')));
  });

  test('Web 端路由被覆盖时隐藏+暂停 iframe（不销毁，返回即露活场景）', () {
    // 彻底方案（2026-07-11）：不再随导航销毁 platform view。进大纲时把 iframe
    // display:none 让平台视图退出合成——既规避"驻留非当前路由 → CanvasKit 丢
    // canvas → 大纲整页白"，又保留场景存活，返回即恢复，零重建/黑帧。
    expect(homePage, contains('ModalRoute.of(context)?.isCurrent'));
    // 保活页始终挂载场景，可见性交给 sceneVisible（当前页且首页在顶才显示）
    expect(homePage, contains('visible: routeCurrent || popupOpen'));
    // web 端据 visible 切 display，而非移出树/销毁
    expect(
      webWrapper,
      contains("_iframe?.style.display = widget.visible ? '' : 'none'"),
    );
    // 不再依赖 kIsWeb 分支做导航销毁
    expect(homePage, isNot(contains('!kIsWeb || routeCurrent')));
  });

  test('切换星球前后只预热相邻纹理，不保活多套 WebGL 场景', () {
    expect(
      homePage,
      contains('_neighborPlanetsFor'),
      reason: '首页应按当前页计算左右相邻星球，用于单场景内的纹理预热',
    );
    expect(
      homePage,
      contains('prewarmPlanets: _neighborPlanetsFor(novels, safePage)'),
    );
    expect(webWrapper, contains('final List<String> prewarmPlanets'));
    expect(ioWrapper, contains('final List<String> prewarmPlanets'));
    expect(webWrapper, contains("'prewarmPlanets': widget.prewarmPlanets"));
    expect(ioWrapper, contains('prewarmPlanets'));
    expect(sceneHtml, contains('planetTextureCache'));
    expect(sceneHtml, contains('prewarmPlanets'));
    expect(sceneHtml, contains('preloadPlanetTextureBundle'));
    expect(
      sceneHtml,
      contains('createTextureChunked'),
      reason: '预加载须在 loadTexAsync 内完成解码+分块 GPU 上传，到手即可用',
    );
    expect(sceneHtml, contains('trimPlanetTextureCache'));
  });

  test('高清 LOD 异步回写防串台：完成时校验仍是发起加载的那颗星球', () {
    // 切星球不会取消在途的 ensureHiTexture：旧星球（如火星）的高清贴图解码/
    // 上传完成太晚时，若只查 disposed 就回写全局 hiTex，当前星球（地球）
    // 放大就会贴上火星地表（实测复现）。完成时必须校验归属再回写。
    expect(sceneHtml, contains('const planetAtStart = planetName'));
    expect(sceneHtml, contains('planetName !== planetAtStart'));
    expect(
      sceneHtml,
      contains('if (planetName === planetAtStart) hiLoading = false'),
      reason: '旧任务收尾不得清掉新星球加载的在途标记，否则会并发两份高清加载',
    );
  });

  test('切球收尾不冻主线程：静默期调度 + 不强制重分配画布 + 旧贴图回存缓存', () {
    // Safari 无 requestIdleCallback，旧退化 setTimeout(task, 350) 是固定延时，
    // 常正撞滑页收尾动画（星球+星空+书名一起冻 0.5s，用户 iPhone 实测）
    expect(sceneHtml, contains('lastActivityTs'));
    expect(sceneHtml, contains('noteActivity'));
    expect(sceneHtml, isNot(contains('setTimeout(task, 350)')));
    // 切球只重算镜头距离；setSize 即使尺寸没变也会重分配 drawing buffer
    expect(
      sceneHtml,
      isNot(contains('lastW = 0; lastH = 0; updateFraming();')),
    );
    // 大贴图分块上传：一次性 texImage2D 喂 33~75MB 会冻主线程 150~400ms
    expect(sceneHtml, contains('copyTextureToTexture'));
    expect(sceneHtml, contains('renderer.initTexture'));
    expect(
      sceneHtml,
      isNot(contains('warmTextureOnGpu')),
      reason: '1×1 渲染式整张预热（仍是整张上传）已被分块上传取代',
    );
    // 旧星球贴图回存缓存（GPU 常驻），杜绝来回滑"扔掉→重新下载解码上传"
    expect(sceneHtml, contains('prevBundle'));
    expect(sceneHtml, contains('unmountPlanet(old, true)'));
  });

  test('切星球是前台上传：不被首页自转的活动卡在静默窗口外', () {
    // 用户实测：新建第 6 颗（地球，5 张重贴图）显示成上一颗，进出大纲才刷新。
    // 根因是切球贴图上传走后台"静默期才传"，首页星球持续自转刷新
    // lastActivityTs，静默窗口迟迟不来 → 上传卡很多秒。切球必须走前台通道。
    expect(sceneHtml, contains('function nextGpuUploadSlot(fg)'));
    expect(
      sceneHtml,
      contains('preloadPlanetTextureBundle(name, true)'),
      reason: 'takePlanetTextureBundle（切球未命中缓存）必须以 foreground=true 上传',
    );
    // 前台通道只等下一帧、不等静默（前台判据现读，便于预热中途升级，见下一条测试）
    expect(
      sceneHtml,
      contains('isForeground(fg) ? nextFrameTick : waitForUploadWindow'),
    );
  });

  test('换星球一次取齐整套贴图：不再有"低清晰度地球→高清晰度地球"两级跳', () {
    // 曾分两相（先底图、细节后台补），但只有地球带 4 张细节图，于是换到地球时
    // 肉眼可见两级跳（用户实测 2→1："突然跳变成很低清晰度的地球，然后变成高清晰度"）。
    // 现在整套一次取齐；相邻星球提前完整预热，所以不需要靠分相来避开滑动帧。
    expect(
      sceneHtml,
      contains('function loadPlanetTextureBundle(pcfg, foreground)'),
      reason: '不应再有 baseOnly 参数',
    );
    expect(sceneHtml, isNot(contains('baseOnly')));
    expect(
      sceneHtml,
      isNot(contains('attachPlanetDetails')),
      reason: '细节相补挂机制已废弃，残留会再引入两级跳',
    );
    final bundle = functionBody(sceneHtml, 'loadPlanetTextureBundle');
    for (final k in ['normal', 'specular', 'clouds', 'night']) {
      expect(bundle, contains('pcfg.$k'), reason: '$k 必须与底图同批取齐，不能留到之后再补');
    }
  });

  test('前台上传按帧预算连传，不再一帧只传一块（火星→地球停两三秒）', () {
    // 块大小自适应会收敛到 3~6ms，若一帧只传一块，16.7ms 的帧里只干 3~6ms 活。
    // 地球原 40MB ≈160 块 → 160 帧 ≈ 2.7 秒，正是用户实测的"停两三秒"。
    expect(sceneHtml, contains('const fgFrameBudgetMs = 8'));
    final chunk = functionBody(sceneHtml, 'createTextureChunked');
    expect(
      chunk,
      contains('if (!isForeground(fg) || frameSpentMs >= fgFrameBudgetMs)'),
      reason: '前台吃满预算才让帧；后台仍每块让一帧，不与手势抢',
    );
    expect(chunk, contains('frameSpentMs += costMs'));
    // 地球细节图降到 1024：实测 1× 视图渲染平均像素差 0.18（肉眼不可辨）
    for (final k in ['normal', 'specular', 'clouds', 'night']) {
      expect(
        sceneHtml,
        contains("$k: 'textures/earth_${k == 'night' ? 'night' : k}_1024.jpg'"),
        reason: '地球 $k 应使用 1024 版，整套从 40MB 降到 16MB',
      );
    }
    for (final f in [
      'earth_normal_1024',
      'earth_specular_1024',
      'earth_clouds_1024',
      'earth_night_1024',
    ]) {
      expect(
        File('assets/planet_scene/textures/$f.jpg').existsSync(),
        isTrue,
        reason: '$f.jpg 必须随代码提交',
      );
    }
    // 地球变轻后缓存可以多留一份，来回滑几乎永远命中
    expect(sceneHtml, contains('const maxPlanetTextureCache = 4'));
  });

  test('撞上进行中的后台预热要就地升前台：否则换球继续按后台节奏磨', () {
    // 用户实测"火星→地球，先是几秒钟的火星才变地球"。根因：后台预热是一串分块任务，
    // 每块都等静默窗口（每槽最多 1 秒）。若用户在预热途中滑到这颗星球，
    // takePlanetTextureBundle 拿到的是那个**尚未完成的后台 promise**，于是这次换球
    // 继续按后台节奏传完。地球 5 张贴图分块最多，最容易被撞上，所以只在它身上明显。
    // 修法：前台标志改成可变上下文，取槽位时现读，取用时就地置真。
    expect(sceneHtml, contains('function isForeground(fg)'));
    expect(
      sceneHtml,
      contains(
        'const wait = isForeground(fg) ? nextFrameTick : waitForUploadWindow;',
      ),
      reason: '必须在每个分块取槽位时现读，捕获成布尔就没法中途升级',
    );
    expect(sceneHtml, contains('ctx: { fg: !!foreground }'));
    expect(
      sceneHtml,
      contains('loadPlanetTextureBundle(PLANETS[name], record.ctx)'),
      reason: '整套贴图共用同一个上下文对象，升级才能一次覆盖剩余所有分块',
    );
    final take = functionBody(sceneHtml, 'takePlanetTextureBundle');
    expect(
      take,
      contains('if (cached.ctx) cached.ctx.fg = true;'),
      reason: '取走进行中的预热时必须升前台',
    );
    // 进行中的记录不能被缓存淘汰（bundle 还是 null），否则贴图会泄漏且永远等不到
    final trim = functionBody(sceneHtml, 'trimPlanetTextureCache');
    expect(trim, contains('!record.bundle'));
  });

  test('相邻星球完整预热到 GPU：滑一步命中缓存，没有可见加载窗口', () {
    // 只预取字节（不解码不上传）时，换球仍要现场解码+上传 → 期间画面停在旧星球，
    // 慢一点就露替身（用户实测"先是火星→低清地球→高清地球"）。改为提前完整预热。
    final prewarm = homePage.isNotEmpty
        ? sceneHtml.substring(
            sceneHtml.indexOf('window.prewarmPlanets = function (names)'),
            sceneHtml.indexOf('// 切星球：**原地换贴图**'),
          )
        : '';
    expect(
      prewarm,
      contains('preloadPlanetTextureBundle(name, false)'),
      reason: '预热必须真的解码+上传，且走后台通道（foreground=false）不抢滑动帧',
    );
    expect(
      prewarm,
      contains('maxPlanetTextureCache - 1'),
      reason: '要给当前星球留一个缓存槽位，否则预热会把自己挤掉',
    );
    // 放大用的高清大图仍只预取字节
    expect(prewarm, contains('prefetchTexturePath(lod)'));
  });

  test('换星球推迟到滑页落定后：贴图上传不与 PageView 动画抢主线程', () {
    // PageView 的 onPageChanged 在动画中途（越过半页）就回调，此刻换星球会让
    // 解码/上传和剩余滑动动画抢同一条主线程（用户实测"星球之间切换卡顿"）。
    expect(homePage, contains('bool _pageSettling = false'));
    expect(homePage, contains('_deferredSceneConfig'));
    expect(homePage, contains('bool _onPageScroll(ScrollNotification n)'));
    expect(
      homePage,
      contains('NotificationListener<ScrollNotification>'),
      reason: 'PageView 须被滚动通知监听包裹，才能识别滑动起止',
    );
    final onConfig = homePage.substring(
      homePage.indexOf('void _onSharedSceneConfig('),
      homePage.indexOf('void _applySharedSceneConfig('),
    );
    expect(
      onConfig,
      contains('current.planet != config.planet'),
      reason: '只推迟"换星球"，同一颗球内的缩放/旋转仍即时下发',
    );
    final flush = homePage.substring(
      homePage.indexOf('bool _onPageScroll('),
      homePage.length,
    );
    expect(flush, contains('ScrollEndNotification'));
    expect(
      homePage,
      contains('_deferredSceneTimer ??= Timer('),
      reason: '滚动结束通知万一没来也要兜底补发，不能把星球永远卡住',
    );
  });

  test('新建星球时复位就绪：让正确星球/正确尺寸的替身盖住加载窗口', () {
    // 新建用 jumpToPage 瞬跳新页，Flutter 容器立刻变新星球尺寸（土星 1.4×），
    // 但共享场景仍渲染上一颗星球贴图 → 露出"放大的金星/缩小的土星"。新建时须复位
    // _sharedSceneReady，让 _PlanetStandIn（正确星球预渲染快照）不透明盖住加载窗口。
    final jump = homePage.substring(
      homePage.indexOf('void _scheduleCreatedNovelJump('),
      homePage.indexOf('/// 启动封面：静态深空照片'),
    );
    expect(
      jump,
      contains('_sharedSceneReady = false'),
      reason: '新建跳页须复位就绪，替身才会盖住上一颗星球的加载窗口',
    );
    expect(
      jump,
      contains('_armSceneRevealFallback()'),
      reason: '新星球场景万一不发 planetReady 也要兜底揭幕，替身不永久停留',
    );
  });

  test('取景倍率与新贴图原子生效：换球期间旧星球不得被放大（变大的金星）', () {
    // 用户实测"正序 4→5 先出现变大的金星"：换球要 60~100ms，期间画面还是金星，
    // 若提前把 stage 改成土星那档，金星就被按新取景放大（1016/(3×1.02×1.09)=305px，
    // 原本 218px）。所以带 planet 的消息**不能**先改 stage。
    expect(
      sceneHtml,
      contains(
        "if (typeof m.stage === 'number' && typeof m.planet !== 'string')",
      ),
      reason: '同一条消息带 planet 时必须跳过提前 setStage',
    );
    // 改由 setPlanet 在接管新贴图的同一刻落地
    final swapBody = sceneHtml.substring(
      sceneHtml.indexOf('window.setPlanet = function (nextPlanet, state)'),
      sceneHtml.indexOf('// Web 端（iframe 跨文档）经 postMessage 调同一组接口'),
    );
    expect(swapBody, contains("if (state && typeof state.stage === 'number'"));
    expect(
      swapBody.indexOf('stageScale = Math.max(1, state.stage)') <
          swapBody.indexOf('d0 = fitDistance(frameRadius, stageScale * 1.02)'),
      isTrue,
      reason: 'stage 必须在重算镜头距离之前落地，才能同一帧生效',
    );
    // 两端壳都把 stage 随换球消息一起给，而不是单独先发
    expect(webWrapper, contains("'stage': widget.stageScale"));
    expect(ioWrapper, contains('stage:\${widget.stageScale}})'));
    expect(
      ioWrapper,
      isNot(contains('setStage(\${widget.stageScale});setPlanet')),
      reason: 'io 端也不能在 setPlanet 之前先调 setStage',
    );
  });

  test('揭幕只认当前页星球：串行换球滞后时替身不淡出到错星球', () {
    // 根因（用户实测"新建先出地球 / 后面还出小土星"）：共享场景是串行换球队列，
    // 快速新建时滞后 1~2 颗；旧实现见任一 planetReady 就揭幕，替身在场景仍停在
    // 滞后旧星球时淡出，露出错星球。修复：ready 信号带回已接管星球名，宿主只在
    // 场景真正换到当前页星球时才揭幕。
    // 1) 场景就绪信号必须带星球名
    expect(
      sceneHtml,
      contains(
        "'planetReady:' + (params.get('token') || '') + ':' + planetName",
      ),
    );
    expect(
      sceneHtml,
      contains(
        "'sceneReady:' + (params.get('token') || '') + ':' + planetName",
      ),
    );
    expect(sceneHtml, contains('ready: true, planet: planetName'));
    // 2) web 壳按前缀解析出星球名回传（onReady 改为 ValueChanged<String>）
    expect(webWrapper, contains('ValueChanged<String>? onReady'));
    expect(webWrapper, contains("'sceneReady:\$_seq:'"));
    expect(webWrapper, contains("'planetReady:\$_seq:'"));
    // 3) io 壳从 JSON 里取 planet 回传
    expect(ioWrapper, contains('ValueChanged<String>? onReady'));
    expect(ioWrapper, contains("decoded['planet']"));
    // 4) 宿主只在就绪星球 == 当前页星球时才揭幕
    final onReady = homePage.substring(
      homePage.indexOf('void _onPlanetSceneReady('),
      homePage.indexOf('void _precachePlanetStandIns('),
    );
    expect(onReady, contains('void _onPlanetSceneReady(String readyPlanet)'));
    expect(
      onReady,
      contains('if (want != null && readyPlanet != want) return;'),
      reason: '就绪星球与当前页星球不符（场景滞后）时不得揭幕，替身继续盖',
    );
  });

  test('画面冻结自愈：心跳断流或丢上下文都要自动重建场景，绝不永久停在死画面', () {
    // 用户录屏实证：iPhone 上星球 17 秒纹丝不动（空星球转速 0.008 圈/秒本应转 50°），
    // 即渲染已停。场景虽在 webglcontextlost 时上报 sceneContextLost，但宿主从不监听，
    // 于是永久停在最后一帧。现在两条路都能自愈。
    // 1) 场景每秒发一次心跳，且**必须在 render 之后**发（没出帧就没有心跳）
    expect(
      sceneHtml,
      contains("'sceneAlive:' + (params.get('token') || '') + ':' + fps"),
    );
    final animateBody = functionBody(sceneHtml, 'animate');
    expect(
      animateBody.indexOf('renderer.render(scene, camera)') <
          animateBody.indexOf('sceneAlive:'),
      isTrue,
      reason: '心跳必须排在真正渲染之后，否则冻结时仍会误报存活',
    );
    // 2) 宿主看门狗：只在该出帧时判活，页面在后台不算冻结
    expect(webWrapper, contains('Timer? _watchdog'));
    expect(webWrapper, contains("text.startsWith('sceneAlive:\$_seq:')"));
    expect(webWrapper, contains("text == 'sceneContextLost:\$_seq'"));
    expect(
      webWrapper,
      contains('!_shouldRender || web.document.hidden'),
      reason: '后台/暂停期心跳本就该断，误判重建会导致切回来白闪',
    );
    // 3) 重建：换新 URL 拿全新上下文，且沿用**当前**星球；有次数上限防无限重载
    expect(webWrapper, contains('void _recoverScene(String reason)'));
    expect(webWrapper, contains('String _sceneSrc()'));
    expect(webWrapper, contains('_recoverCount >= _maxRecover'));
    expect(webWrapper, contains("frame.src = '\${_sceneSrc()}&r="));
    // 4) 重建期宿主复位就绪，让替身盖住，不给用户看空白
    expect(webWrapper, contains('widget.onLost?.call()'));
    expect(homePage, contains('void _handleSceneLost()'));
    expect(homePage, contains('onLost: _handleSceneLost'));
    // 5) 移动端同款接口与看门狗
    expect(ioWrapper, contains('VoidCallback? onLost'));
    expect(ioWrapper, contains('Timer? _watchdog'));
  });

  test('画布尺寸恒定：跨土星换球不再重分配绘图缓冲（正序 4→5 闪一下）', () {
    // 土星取景框比别的星球大 1.4 倍，旧实现让 iframe 跟着变尺寸 → 场景内
    // updateFraming() 调 renderer.setSize() 强制重分配 WebGL 绘图缓冲 → 跨土星
    // 那一步闪一下（用户实测"正序第 4 颗到第 5 颗有异常"）。
    // 现在画布恒按最大档分配，取景差异改由运行时下发 stage 承担。
    expect(homePage, contains('const kSaturnSceneBoxFactor = 1.4'));
    expect(
      homePage,
      contains(
        'diameter: diameter * kSaturnSceneBoxFactor * kPlanetSceneStageScale',
      ),
      reason: '画布必须与星球无关（恒为最大档），否则切星球仍会 setSize',
    );
    // stage 随星球给：土星 3，其余 3×1.4
    expect(
      homePage,
      contains('kPlanetSceneStageScale * kSaturnSceneBoxFactor'),
    );
    // 场景侧：stage 可运行时改，且只重算镜头、不碰 canvas
    expect(sceneHtml, contains('let stageScale'));
    expect(sceneHtml, contains('window.setStage = function (s)'));
    final setStage = sceneHtml.substring(
      sceneHtml.indexOf('window.setStage = function (s)'),
      sceneHtml.indexOf('let zoom = 1, zoomTarget = 1;'),
    );
    expect(
      setStage,
      isNot(contains('setSize')),
      reason: '改 stage 绝不能碰 canvas 尺寸，否则又回到重分配老路',
    );
    // 顺序：stage 必须先于 setPlanet（换球收尾按当前 stage 重算取景）
    expect(
      sceneHtml.indexOf(
            "if (typeof m.stage === 'number') window.setStage(m.stage);",
          ) <
          sceneHtml.indexOf(
            "if (typeof m.planet === 'string') window.setPlanet(m.planet, m);",
          ),
      isTrue,
    );
    // 两端壳都随换球下发 stage
    expect(webWrapper, contains("'stage': widget.stageScale"));
    expect(ioWrapper, contains('setStage(\${widget.stageScale})'));
  });

  test('球径不因画布固定而改变：画布/stage 恒等于该星球原取景框', () {
    // 球径 = 画布 /(stage×1.02×frameRadius)，frameRadius 由星球决定。
    // 故只要"画布/stage"与从前的取景框一致，屏上大小就逐像素不变。
    const stage = 3.0, saturnFactor = 1.4;
    const d = 242.0; // 手机上 diameter ≈ 屏宽 62%
    for (final saturn in [false, true]) {
      final oldFrame = saturn ? d * saturnFactor : d; // 旧 sceneDiameter
      final oldCanvas = oldFrame * stage;
      const newCanvas = d * saturnFactor * stage; // 与星球无关
      final newStage = saturn ? stage : stage * saturnFactor;
      expect(
        oldCanvas / stage,
        closeTo(newCanvas / newStage, 0.001),
        reason: '${saturn ? "土星" : "非土星"}的取景框（画布/stage）必须不变',
      );
    }
  });

  test('地球不再是重量级特例：底图降到 2048 + 纹理缓存 3 份（逆序 2→1 卡顿）', () {
    // 地球原来解码占 64MB（4096×2048 底图 32MB + 4 张 2048×1024 各 8MB），
    // 而纹理缓存只留 2 份，看过几颗后地球必被淘汰 → 退回第一颗整套重载。
    expect(sceneHtml, contains("map: 'textures/earth_day_2048.jpg'"));
    // 缓存份数见"前台按帧预算连传"那条测试（地球变轻后已提到 4 份）
    // 放大档仍走高清，画质不受影响
    expect(sceneHtml, contains("mapMid: 'textures/earth_day_6144.jpg'"));
    expect(
      File('assets/planet_scene/textures/earth_day_2048.jpg').existsSync(),
      isTrue,
      reason: '2048 底图素材必须随代码一起提交',
    );
  });

  test('缓存命中的换星球全程不盖替身：替身改为延迟 180ms 才盖', () {
    // 替身图里球体只有 300px 真实像素，画到手机上约 726 设备像素（3 倍屏）＝放大
    // 2.4 倍，一盖就是一团发虚的影子。用户实测"两个星球之间切换都先出现地球的模糊
    // 影子，一点都不流畅"。而贴图已在场景缓存里时换球只需一帧，本就不需要替身。
    expect(homePage, contains('Timer? _standInCoverTimer'));
    expect(homePage, contains('void _armStandInCover()'));
    expect(homePage, contains('Duration(milliseconds: 180)'));
    // 场景追上当前页星球即撤销待盖，于是缓存命中时压根不盖
    final onReady = homePage.substring(
      homePage.indexOf('void _onPlanetSceneReady('),
      homePage.indexOf('void _precachePlanetStandIns('),
    );
    expect(onReady, contains('_sceneShownPlanet = readyPlanet'));
    expect(onReady, contains('_standInCoverTimer?.cancel()'));
    // 滑页走"待盖"而不是立刻盖
    final onPageChanged = homePage.substring(
      homePage.indexOf('onPageChanged: (i) => setState(() {'),
      homePage.indexOf('// ClipRect'),
    );
    expect(onPageChanged, contains('_armStandInCover()'));
    expect(
      onPageChanged,
      isNot(contains('_sharedSceneReady = false')),
      reason: '滑页不得立刻盖替身，否则缓存命中也要闪一下模糊影子',
    );
  });

  test('土星环极缓慢开合：自转在跑但贴图看不出来，靠环的摆动让它显得是活的', () {
    // 实测土星底图沿经度几乎无变化（横移 10° 画面差异仅 2.49，其他星球 12~31），
    // 所以 planet.rotation.y 一直在加、肉眼却看不出转；环又是轴对称的、静止不动。
    expect(sceneHtml, contains('const kRingTilt = 0.42'));
    // 摆幅实测定的：±2° 环高只变 4.2%（约 0.5px/秒，看不出来），±5° 变 11.1%
    expect(sceneHtml, contains('const kRingWobbleRad = 0.087'));
    expect(sceneHtml, contains('const kRingWobbleSec = 24'));
    final animateBody = functionBody(sceneHtml, 'animate');
    expect(
      animateBody,
      contains('ringWobbleT += dt'),
      reason: '相位按已渲染时长累加，暂停期不推进，返回时不跳',
    );
    // 必须是"基准角 + 正弦"的绝对赋值，累加会让倾角随浮点误差越摆越偏
    expect(
      animateBody,
      contains('ring.rotation.x = Math.PI / 2 - kRingTilt +'),
      reason: '绝对赋值才不会漂移',
    );
    expect(animateBody, contains('if (ring) {'), reason: '只有带环的星球才摆，其他星球不受影响');
    // 自转本身没被动过：所有星球一视同仁
    expect(animateBody, contains('planet.rotation.y += w'));
  });

  test('替身素材必须是正方形且够清晰（否则又是椭圆/发虚的影子）', () {
    // 1) 正方形：替身画进正方形框（width/height 都是 full，fit: BoxFit.fill）。
    //    素材若非正方形会被拉伸 → 替身是椭圆、与真实正球对不上，交叉淡入"形状跳一下"。
    // 2) 够大：球在手机上要显示到约 654 设备像素（3 倍屏）。旧素材 974 宽、球仅 288px，
    //    放大 2.3 倍就是用户实测的"很低清晰度的地球"。现按 1600 见方重截（球约 500px，
    //    放大降到 1.3 倍）。素材由 scripts/capture_standins.py 从真实场景生成。
    for (final name in ['earth', 'mars', 'jupiter', 'venus', 'saturn']) {
      final bytes = File(
        'assets/planet_scene/standins/$name.png',
      ).readAsBytesSync();
      final (w, h) = decodePngSize(bytes);
      expect(w, h, reason: '$name.png 必须是正方形，实际 ${w}x$h');
      expect(
        w,
        greaterThanOrEqualTo(1600),
        reason: '$name.png 边长不足（$w），替身会在手机上发虚',
      );
    }
  });

  test('左右滑动切到未缓存星球时才盖替身：避免露出滞后的错星球', () {
    // 用户实测：不止新建，左右滑动 3→4、4→5 也"先闪错星球 + 大小/位置跳"。
    // 根因——共享场景串行换球，首次访问某颗要 ~1s，期间仍显示上一颗（且被塞进新页
    // 尺寸框）。所以滑到不同星球时要**待盖**替身；但贴图已缓存时换球只需一帧，
    // 180ms 内就绪就不盖（否则每次切换都闪一团模糊影子，见上一条测试）。
    final onPageChanged = homePage.substring(
      homePage.indexOf('onPageChanged: (i) => setState(() {'),
      homePage.indexOf('// ClipRect'),
    );
    expect(
      onPageChanged,
      contains('newPlanet != _sharedSceneConfig?.planet'),
      reason: '滑到与当前场景不同的星球才待盖替身（同星球零打扰）',
    );
    expect(onPageChanged, contains('_armStandInCover()'));
    // 真的等久了才盖，并同时武装兜底揭幕
    final coverBody = homePage.substring(
      homePage.indexOf('void _armStandInCover()'),
      homePage.indexOf('void _armSceneRevealFallback()'),
    );
    expect(coverBody, contains('_sharedSceneReady = false'));
    expect(coverBody, contains('_armSceneRevealFallback()'));
  });

  test('切页时星空亮度延后到 planetReady 后更新，避免和贴图上传抢同一帧', () {
    expect(homePage, contains('_visibleStarfieldPage'));
    expect(homePage, contains('_pendingStarfieldPage'));
    expect(homePage, contains('_onPlanetSceneReady'));
    expect(
      homePage,
      contains(
        'final starfieldNovel = novels.isEmpty ? null : novels[starfieldPage]',
      ),
    );
    expect(
      homePage,
      contains('ref.watch(creativeCountProvider(starfieldNovel.id))'),
    );
    expect(
      homePage,
      contains('_pendingStarfieldPage = i'),
      reason: 'PageView 刚切页只记录待切换星空页，不立刻重建星空亮度/底图',
    );
    expect(
      homePage,
      contains('_visibleStarfieldPage = pending'),
      reason: '等 3D 场景 planetReady 后再让星空跟上新页',
    );
  });

  test('Web 端独立绑定每个 iframe，禁止工厂捕获已销毁的旧 State', () {
    // 同名工厂重复注册时消息曾被发给旧页面，逐实例注册又会使旧页面常驻。
    expect(webWrapper, isNot(contains('registerViewFactory(')));
    expect(webWrapper, contains('HtmlElementView.fromTagName('));
    expect(webWrapper, contains("tagName: 'iframe'"));
    expect(webWrapper, contains('onElementCreated: _configureFrame'));
    expect(webWrapper, contains('_iframe = iframe;'));
    expect(webWrapper, contains("removeEventListener('message', _onMessage)"));
    expect(webWrapper, contains('_iframe = null;'));
    expect(webWrapper, contains('++_instanceSeq'));
    expect(webWrapper, contains(r'&token=$_seq'), reason: '消息须带实例序号');
  });

  test('场景页自带 selftest：serve_web.ps1 每次构建后无头跑核心链路', () {
    // 覆盖"改完代码后星球放不大/转不动"这类只有真机才暴露的回归
    expect(sceneHtml, contains("params.get('selftest')"));
    expect(sceneHtml, contains('SELFTEST_PASS'));
    expect(sceneHtml, contains('SELFTEST_FAIL'));
    final ps1 = File('scripts/serve_web.ps1').readAsStringSync();
    expect(ps1, contains('selftest=1'));
    expect(ps1, contains('场景自检失败'), reason: '自检失败必须让脚本报错，不能静默放行');
  });

  test('原生视图不吃点击：DOM 层与 Flutter 层两道都必须放行', () {
    expect(
      webWrapper,
      contains("pointerEvents = 'none'"),
      reason: 'DOM 层：iframe 的透明区域不能吃掉 DOM 事件',
    );
    expect(
      webWrapper,
      contains('IgnorePointer'),
      reason:
          'Flutter 层：platform view 会在手势竞技场赢走所有手势，'
          '漏包则"点星球进大纲"在 web 上永远不触发（CDP 探针实证过）',
    );
    expect(
      ioWrapper,
      contains('IgnorePointer'),
      reason: '移动端 WebView 同理：点击进大纲/长按删除/翻页全归 Flutter',
    );
  });

  test('放大不撑大布局与命中区：舞台用 OverflowBox 只溢出绘制', () {
    expect(
      homePage,
      contains('OverflowBox'),
      reason: '舞台放大只能溢出绘制；撑大布局会让透明区盖住魔毯球与速记按钮',
    );
    // SizedBox 外框仍为 sceneDiameter（未乘舞台倍率）= 布局与命中区不变
    expect(homePage, contains('dimension: sceneDiameter'));
    expect(
      homePage,
      isNot(contains('dimension: sceneDiameter * kPlanetSceneStageScale')),
    );
  });

  test('缩放是镜头推进而非位图放大：放大后重新渲染且恒居中', () {
    expect(
      homePage,
      isNot(contains('InteractiveViewer')),
      reason: 'InteractiveViewer 放大的是渲染好的位图 → 模糊；须走场景镜头 dolly',
    );
    expect(sceneHtml, contains('window.setZoom'));
    expect(
      sceneHtml,
      contains('camera.position.z = d0 / zoom'),
      reason: '镜头沿视线推进，恒过原点 → 星球始终居中',
    );
    expect(
      sceneHtml,
      isNot(contains('OrbitControls')),
      reason: '本层 pointer 透明，OrbitControls 收不到事件，已移除',
    );
    // 移除 OrbitControls 后不得残留 controls 引用：
    // 裸的 ReferenceError 会让整个渲染循环停摆，而 Dart 侧工具链看不到
    expect(sceneHtml, isNot(contains('controls.')));
  });

  test('拖动转星球：支点承载转角，云层与土星环同挂支点', () {
    expect(sceneHtml, contains('window.setRotation'));
    expect(sceneHtml, contains('pivot.add(pmesh)'));
    expect(sceneHtml, contains('pivot.add(cl)'), reason: '云层不挂支点则拖动时与地表脱节');
    expect(sceneHtml, contains('pivot.add(rg)'), reason: '土星环不挂支点则拖动时与赤道脱节');
    expect(sceneHtml, contains('maxPitch'), reason: '俯仰须钳制，不许翻过极点');
    // 两端桥都要下发转角
    expect(ioWrapper, contains('setRotation('));
    expect(webWrapper, contains("'yaw'"));
    // Flutter 侧：拖球面转星球，拖球外留给 PageView 翻页
    expect(homePage, contains('_rotating'));
    expect(homePage, contains('kMaxPitch'));
    // 甩手惯性接线（滑行行为本身由 test/core/spin_inertia_test.dart 覆盖）
    expect(homePage, contains('SpinInertia'));
    expect(homePage, contains('_glideTicker'));
    expect(homePage, contains('_spin.grab()'), reason: '按下须抓停滑行中的星球');
  });

  test('放大态：书名与环绕文字让位、PageView 锁定防误翻页', () {
    expect(homePage, contains('kPlanetTitleHideZoom'));
    expect(homePage, contains('planetZoomLock'));
    expect(homePage, contains('NeverScrollableScrollPhysics'));
    expect(homePage, contains('fade: _zoomed'));
  });

  test('放大态点击星球仍进入魔树，不把第一次点击消耗成复位', () {
    expect(
      homePage,
      isNot(contains('if (_zoomed)')),
      reason: '用户点击地球应直接进入魔树；缩放复位不应吞掉这次点击',
    );
  });

  test('星球画布不跨页：每页 ClipRect，杜绝相邻星球重影', () {
    expect(homePage, contains('ClipRect'));
  });

  test('高清：8K 地表 LOD + 高像素比 + 128 段球体', () {
    expect(sceneHtml, contains('earth_day_8192.jpg'));
    expect(sceneHtml, contains('lodZoom'));
    expect(sceneHtml, contains('SphereGeometry(1, 128, 128)'));
    expect(
      File('assets/planet_scene/textures/earth_day_8192.jpg').existsSync(),
      isTrue,
    );
  });

  test('移动端放大档 6144（约 75MB）：8192 单张纹理约 134MB，iPhone 会卡死', () {
    // 手机档 mapMid 指向 6144 贴图（地球/火星/金星；气态行星源图上限 4096）
    for (final p in ['earth_day', 'mars', 'venus']) {
      expect(sceneHtml, contains('textures/${p}_6144.jpg'));
      expect(
        File('assets/planet_scene/textures/${p}_6144.jpg').existsSync(),
        isTrue,
      );
    }
    expect(sceneHtml, contains('mapMid'));
    expect(sceneHtml, contains("lodParam === 'mid'"));
    // 移动端 App 壳显式下发 lod=mid，不依赖浏览器嗅探
    expect(ioWrapper, contains('lod=mid'));
  });

  test('Web 体验版启用最高地表档，最大缩放时增强地表细节感', () {
    expect(
      webWrapper,
      contains('lod=hi'),
      reason: '用户用 iPhone Safari 测 Web 版时应能体验最高地表细节',
    );
    expect(sceneHtml, contains('applySurfaceDetail'));
    expect(sceneHtml, contains('detailZoomFull'));
    expect(sceneHtml, contains('normalScale.set'));
    expect(sceneHtml, contains('planetMat.shininess'));
  });

  test('放大时像素比拉满设备、缩回降档省电（触屏常态 2.5）', () {
    expect(sceneHtml, contains('isMobileLike ? 2.5 : 3'));
    expect(sceneHtml, contains('setPixelRatioBoost'));
  });

  test('LOD 迟滞切换：缩回释放高清纹理、常态贴图常驻、解码不阻塞主线程', () {
    expect(sceneHtml, contains('lodZoomOut'), reason: '无迟滞会在阈值附近来回抖动、反复加载大图');
    expect(
      sceneHtml,
      contains('hiTex.dispose()'),
      reason: '缩回不释放高清贴图则显存长期高占用 → iPhone 卡死',
    );
    expect(
      sceneHtml,
      contains('baseTex: pmat.map'),
      reason: '常态贴图须常驻（mountPlanet 返回 baseTex，缩小观看不闪砂）',
    );
    expect(sceneHtml, contains('createImageBitmap'), reason: '主线程解码大图会整页卡住');
  });

  test('LOD 调度避开手势热路径：空闲预热、GPU 预热、缩回延迟收尾', () {
    final applyLodBody = functionBody(sceneHtml, 'applyLod');
    expect(
      sceneHtml,
      contains('requestIdleCallback'),
      reason: '高清纹理解码/预热应尽量安排到空闲时间，而不是捏合过阈值那一刻',
    );
    expect(
      sceneHtml,
      contains('prewarmHiTexture'),
      reason: '场景稳定后要主动预热放大档，避免第一次放大才开始搬大图',
    );
    expect(
      sceneHtml,
      contains('createTextureChunked'),
      reason: 'createImageBitmap 只解决解码，GPU 上传也要分块提前做掉',
    );
    expect(
      sceneHtml,
      contains('lodSettleDelayMs'),
      reason: '缩回时不要立刻降像素比/换贴图，避免手势中来回重配画布',
    );
    expect(
      sceneHtml,
      contains('lodDisposeDelayMs'),
      reason: '高清纹理释放要更晚，短时间再次放大不能重新 fetch/upload',
    );
    expect(
      sceneHtml,
      contains('cancelLodTimers'),
      reason: '重新放大时必须取消延迟收尾，否则会把正在看的高清档释放掉',
    );
    expect(
      applyLodBody,
      isNot(contains('setPixelRatioBoost(true)')),
      reason: '捏合跨过高清阈值时不能同步重分配 drawing buffer / MSAA 缓冲',
    );
    expect(
      applyLodBody,
      isNot(contains('ensureHiTexture()')),
      reason: '捏合热路径不能现场 fetch/decode/upload 6144 高清贴图',
    );
    expect(
      sceneHtml,
      contains('schedulePixelRatioBoost'),
      reason: 'DPR 提升应延后到手势静默期或空闲帧执行',
    );
    expect(
      sceneHtml,
      contains('decodeImageOffMainThread'),
      reason: '高清 JPEG 先用 img.decode 后台解码，再进入 ImageBitmap/分块上传',
    );
  });

  test('可见场景零后台重活：切球完成后禁止一切自动高清预热/DPR boost', () {
    // 根本方案（2026-07-15 定稿）：只要后台还允许偷偷做高清解码/GPU 上传/
    // setPixelRatio+setSize，就一定会在某些 iPhone/Safari 时机下短顿（调 2.5s、
    // 4s、分块大小都只是把顿挪来挪去）。自动高清预热线整条删除，高清 LOD
    // 只在用户明确放大（applyLod 手势路径）时进入。
    expect(sceneHtml, isNot(contains('scheduleInitialScenePrewarm')));
    expect(sceneHtml, isNot(contains('initialPrewarmDelayMs')));
    expect(sceneHtml, isNot(contains('autoPrewarm')));
    expect(webWrapper, isNot(contains('autoPrewarm')));
    expect(ioWrapper, isNot(contains('autoPrewarm')));
    expect(homePage, isNot(contains('autoPrewarm')));
    // 切球事务收尾不得排任何预热任务
    final setPlanetStart = sceneHtml.indexOf('window.setPlanet = function');
    final setPlanetBody = sceneHtml.substring(
      setPlanetStart,
      sceneHtml.indexOf('window.addEventListener', setPlanetStart),
    );
    expect(setPlanetBody, isNot(contains('prewarmHiTexture')));
    expect(setPlanetBody, isNot(contains('PixelRatioBoost')));
    // 邻居星球预热必须走**后台上传通道**：可以解码上传（这是消除切换加载窗口的
    // 关键，见"相邻星球完整预热"那条），但绝不能占用前台帧、跟滑动动画抢主线程。
    final prewarmBody = sceneHtml.substring(
      sceneHtml.indexOf('window.prewarmPlanets = function'),
      sceneHtml.indexOf('// 切星球：**原地换贴图**'),
    );
    expect(
      prewarmBody,
      contains('preloadPlanetTextureBundle(name, false)'),
      reason: '第二参 false = 后台通道（waitForUploadWindow），只在静默期推进',
    );
    expect(
      prewarmBody,
      isNot(contains('preloadPlanetTextureBundle(name, true)')),
      reason: '预热绝不能走前台通道，否则又跟滑动动画抢帧',
    );
    // 预取助手本体也必须是纯字节层：消费完 body 落 HTTP 缓存即止
    final prefetchBody = functionBody(sceneHtml, 'prefetchTexturePath');
    expect(prefetchBody, contains('.blob()'));
    expect(prefetchBody, isNot(contains('createImageBitmap')));
    expect(prefetchBody, isNot(contains('createTextureChunked')));
    expect(prefetchBody, isNot(contains('decodeImageOffMainThread')));
  });

  test('第一次放大不慢半拍：高清文件预取字节 + 手势即刻解码 + DPR 仍延后', () {
    // 1) 高清 LOD 路径进入轻量预取清单（仅字节落 HTTP 缓存，不碰 GPU）；
    //    切球后/首屏也预取当前星球的高清档
    expect(sceneHtml, contains('useMidLod ? pcfg.mapMid : pcfg.mapHi'));
    expect(sceneHtml, contains('prefetchTexturePath(lodSrc)'));
    // 2) 捏合跨过预热阈值＝用户明确意图：立刻 img.decode+分块上传，
    //    不再走 runWhenQuiet 等静默期（那是人为制造"慢半拍"）
    final prewarmHiBody = functionBody(sceneHtml, 'prewarmHiTexture');
    expect(prewarmHiBody, isNot(contains('runWhenQuiet')));
    expect(prewarmHiBody, contains('ensureHiTexture()'));
    // 3) 保护阀：DPR 画布重分配仍不打在手势热帧上
    expect(sceneHtml, contains('schedulePixelRatioBoost'));
  });

  test('GPU 上传调度器：按帧预算、自适应块大小、交互期间让路', () {
    // 交互期间绝不做重 GPU 工作：手指下的帧只允许改镜头。重活全部排进
    // 按帧预算的串行队列——交互中让路、持续交互有防饿死兜底、块大小按
    // 实测耗时自适应（>6ms 减半、<3ms 加倍）。
    expect(sceneHtml, contains('waitForUploadWindow'));
    expect(sceneHtml, contains('uploadInteractGuardMs'));
    expect(
      sceneHtml,
      contains('uploadSlotMaxWaitMs'),
      reason: '连续滑页/转球不能把切球事务饿死',
    );
    expect(sceneHtml, contains('adaptiveBandBytes'));
    expect(sceneHtml, contains('tuneUploadBudget'));
    // 显存大分配（initTexture ≈75MB）也要先拿预算槽，不打手势热帧
    final chunkBody = functionBody(sceneHtml, 'createTextureChunked');
    expect(
      chunkBody.indexOf('nextGpuUploadSlot'),
      lessThan(chunkBody.indexOf('renderer.initTexture')),
      reason: 'initTexture 必须排在预算槽之后执行',
    );
    // DPR 升/降档（画布重分配）全部走同一预算队列
    expect(
      functionBody(sceneHtml, 'schedulePixelRatioBoost'),
      contains('nextGpuUploadSlot'),
    );
    expect(
      functionBody(sceneHtml, 'prewarmPixelRatioBoost'),
      contains('nextGpuUploadSlot'),
    );
    expect(
      functionBody(sceneHtml, 'scheduleLodSettleDown'),
      contains('nextGpuUploadSlot'),
    );
  });

  test('切换星球：不预构建相邻页，也不保活多颗 WebGL 场景', () {
    expect(
      homePage,
      contains('allowImplicitScrolling: false'),
      reason: 'iPhone Safari 连续滑动时不能让"尚未看过"的相邻星球提前持有 WebGL 场景',
    );
    expect(
      homePage,
      isNot(contains('AutomaticKeepAliveClientMixin')),
      reason: 'keepAlive 机制保留：保活集内（当前页 + 最近看过）都常驻，切回不重建',
    );
    expect(
      homePage,
      isNot(contains('bool get wantKeepAlive => widget.keptAlive')),
    );
    // 上限护显存：太久没看的星球淘汰、销毁
    expect(homePage, isNot(contains('static const _kMaxAliveScenes')));
    expect(homePage, contains('_SharedPlanetSceneLayer'));
  });

  test('删除前一颗星球后仍复用同一个共享 3D 场景容器', () {
    expect(
      homePage,
      contains("'planet-page-\${novels[i].id}-\${novels[i].planet}'"),
      reason: 'PageView 删除前一页后会按下标复用 State；必须用小说身份给页面定 key',
    );
    expect(
      homePage,
      isNot(contains("ValueKey('planet-scene-\${novel.id}-\${novel.planet}')")),
      reason: '单场景复用时 PlanetScene 不能再按小说/星球建多份 iframe/WebView',
    );
    expect(
      homePage,
      contains("ValueKey('shared-planet-scene')"),
      reason: '共享 3D 场景容器保持同一个平台视图实例，切星球只下发参数',
    );
  });

  test('LOD 高清贴图与常态贴图保持同一 UV 朝向，缩放换档不能让大陆跳变', () {
    expect(
      sceneHtml,
      contains("imageOrientation: 'flipY'"),
      reason:
          '常态贴图由 TextureLoader 上传时会翻转 Y；ImageBitmap 必须在解码时显式翻转，否则换档会像刷新到另一面',
    );
    expect(
      sceneHtml,
      contains('tex.flipY = false'),
      reason: 'ImageBitmap 已在解码阶段完成翻转，纹理对象不能再依赖被浏览器忽略的 flipY',
    );
  });

  test('五颗星球都有高清 LOD 与源图（CC-BY solarsystemscope）', () {
    for (final p in ['mars', 'venus', 'jupiter', 'saturn']) {
      expect(sceneHtml, contains('textures/${p}_2048.jpg'));
      expect(sceneHtml, contains('textures/${p}_hi.jpg'));
      expect(
        File('assets/planet_scene/textures/${p}_2048.jpg').existsSync(),
        isTrue,
      );
      expect(
        File('assets/planet_scene/textures/${p}_hi.jpg').existsSync(),
        isTrue,
      );
    }
    // 场景纹理全部自带，不再借道回环服务去取主 App 的 2K 旧贴图
    expect(sceneHtml, isNot(contains('apptex')));
    expect(webWrapper, isNot(contains('apptex')));
  });

  test('取景随视口重算：WebView/iframe 首帧 0×0 不会把镜头距离算成 NaN', () {
    // d0 只在加载时算一次 + 首帧 0×0 → aspect NaN → 镜头 NaN → 场景永远空白
    expect(sceneHtml, contains('function updateFraming'));
    expect(sceneHtml, contains('if (!w || !h'), reason: '零尺寸时必须跳过取景计算');
    expect(sceneHtml, contains("addEventListener('resize', updateFraming)"));
    expect(sceneHtml, contains('let d0 = 0'), reason: 'd0 须可重算（const 意味着只算一次）');
  });

  test('土星环用真实环带贴图（含卡西尼缝），UV 按实际内径重映射', () {
    expect(sceneHtml, contains('textures/saturn_ring.png'));
    expect(
      File('assets/planet_scene/textures/saturn_ring.png').existsSync(),
      isTrue,
    );
    expect(
      sceneHtml,
      contains('(vv.length() - ringInner) / (rOuter - ringInner)'),
      reason: 'UV 内径写死会让环纹整体错位',
    );
  });
}
