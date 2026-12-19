import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'scene_server.dart';

/// 真实 3D 星球——移动端实现（WebView + three.js 场景层，P1 验证报告定稿路线）
///
/// 与旧 PlanetView/SaturnView 同位替换：
/// - IgnorePointer 包裹——本层不接管任何手势，点击进大纲/长按删除/翻页全归 Flutter
/// - 透明背景——星空仍由下层 Flutter 四档银河图负责
/// - 转速跟随创作能量（didUpdateWidget 时经桥下发，无需重建场景）
/// - 土星的 3D 环带在场景内渲染（前后遮挡天然成立，不再需要 2D 贴层）
class PlanetScene extends ConsumerStatefulWidget {
  const PlanetScene({
    super.key,
    required this.planet,
    required this.spin,
    required this.diameter,
    this.stageScale = 1,
    this.zoom = 1,
    this.yaw = 0,
    this.pitch = 0,
    this.prewarmPlanets = const [],
    this.active = true,
    this.visible = true,
    this.onReady,
    this.onLost,
  });

  /// 行星纹理名（earth/mars/jupiter/venus/saturn）
  final String planet;

  /// 自转速度（圈/秒，creative_energy.planetSpin 输出）
  final double spin;

  /// 星球直径（逻辑像素；土星场景自动在此框内缩小球体给环留位）
  final double diameter;

  /// 透明舞台倍率：>1 时初始视觉大小不变，但放大空间更大。
  final double stageScale;

  /// 缩放倍率：下发到场景做**镜头推进**（重新渲染，放大后依然清晰且居中）
  final double zoom;

  /// 拖动转星球的累计偏航/俯仰角（弧度，地球仪手感）
  final double yaw;
  final double pitch;

  /// 相邻星球贴图只预取到 HTTP 缓存层（场景侧不解码、不上传 GPU）：
  /// 可见场景零后台重活，切球事务时再真正解码/分块上传。
  final List<String> prewarmPlanets;

  /// 是否为当前可见页：非当前页暂停场景渲染（多球常驻越用越卡）
  final bool active;

  /// 首页路由是否在最顶（未被大纲页覆盖）。移动端 WebView 全程存活、不销毁；
  /// 覆盖时暂停渲染省电，返回即恢复（接口与 web 端一致）。
  final bool visible;

  /// 场景就绪/换星球接管完成，回传**已接管的星球名**：宿主据此只在场景真正
  /// 换到当前页星球时才淡出替身（快速新建时串行换球会滞后，不能见 ready 就揭幕）。
  final ValueChanged<String>? onReady;

  /// 场景画面冻结、正在自动重建（宿主据此复位就绪、让替身盖住重建窗口）。
  final VoidCallback? onLost;

  @override
  ConsumerState<PlanetScene> createState() => _PlanetSceneState();
}

class _PlanetSceneState extends ConsumerState<PlanetScene> {
  WebViewController? _web;

  /// 最近一次收到场景消息（含每秒 fps 心跳）的时刻：心跳只在真正出帧后发，
  /// 断流即画面冻结（与 web 端同策略）。
  DateTime _lastAlive = DateTime.now();
  Timer? _watchdog;
  bool _loading = false;
  int _recoverCount = 0;
  static const _maxRecover = 3;

  @override
  void initState() {
    super.initState();
    _load();
    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!(widget.active && widget.visible)) {
        _lastAlive = DateTime.now(); // 暂停期不算冻结
        return;
      }
      if (!_loading &&
          DateTime.now().difference(_lastAlive) > const Duration(seconds: 6) &&
          _recoverCount < _maxRecover) {
        _recoverCount++;
        _lastAlive = DateTime.now();
        debugPrint('星球场景自愈重载（连续 6 秒无渲染心跳，第 $_recoverCount 次）');
        widget.onLost?.call();
        _load(reload: true);
      }
    });
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reload = false}) async {
    if (_loading) return;
    _loading = true;
    try {
      final web = _web;
      if (reload && web != null) {
        await web.reload();
      } else {
        await _startScene();
      }
    } catch (error) {
      debugPrint('星球场景启动失败：$error');
      if (mounted) widget.onLost?.call();
    } finally {
      _loading = false;
    }
  }

  Future<void> _startScene() async {
    debugPrint('星球场景: 开始加载 planet=${widget.planet}');
    final port = await ref.read(sceneServerProvider).ensureStarted();
    if (!mounted) return;
    debugPrint('星球场景: 回环服务端口 $port');
    final controller = WebViewController();
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setBackgroundColor(Colors.transparent);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onPageStarted: (u) => debugPrint('星球场景: 页面开始 $u'),
        onPageFinished: (u) async {
          if (!mounted) return;
          final now = widget.active && widget.visible;
          await controller.runJavaScript(
            now ? 'window.resumeRender?.()' : 'window.pauseRender?.()',
          );
        },
        onWebResourceError: (e) =>
            debugPrint('星球场景资源错误: ${e.errorCode} ${e.description}'),
      ),
    );
    await controller.addJavaScriptChannel(
      'SceneBridge',
      onMessageReceived: (msg) {
        if (!mounted) return;
        // 任何一条场景消息（含每秒 fps 心跳）都算存活证据，喂看门狗
        _lastAlive = DateTime.now();
        _recoverCount = 0;
        // 首帧就绪信号（其余为 FPS 遥测，真机验收时读取）：带回已接管星球名，
        // 宿主据此只在场景换到当前页星球时才揭幕替身。
        if (msg.message.contains('"ready":true')) {
          String? planet;
          try {
            final decoded = jsonDecode(msg.message);
            if (decoded is Map && decoded['planet'] is String) {
              planet = decoded['planet'] as String;
            }
          } catch (_) {}
          widget.onReady?.call(planet ?? widget.planet);
        }
      },
    );
    if (!mounted) return;
    await controller.loadRequest(
      Uri.parse(
        'http://127.0.0.1:$port/planet/index.html'
        '?planet=${widget.planet}&spin=${widget.spin}'
        // lod=mid：移动端放大档封顶 4096。8192 单张纹理占显存约 134MB，
        // iPhone Safari/WKWebView 会直接卡死
        '&stage=${widget.stageScale}&lod=mid'
        '&render=${widget.active && widget.visible ? 1 : 0}'
        '&prewarm=${Uri.encodeComponent(widget.prewarmPlanets.join(','))}',
      ),
    );
    if (!mounted) return;
    setState(() => _web = controller);
  }

  @override
  void didUpdateWidget(PlanetScene old) {
    super.didUpdateWidget(old);
    // 切星球：共享场景**原地换贴图**，并合并下发当前视角，避免新星球先按
    // 默认角度亮一帧再收角度"跳一下"（场景侧 setPlanet 第二参 applyViewState）。
    if (old.planet != widget.planet) {
      // stage 随 state 一起给，由场景在接管新贴图的同一刻落地——**不能**先调
      // setStage，否则换球那 60~100ms 里旧星球会被按新取景放大（"变大的金星"）
      _web?.runJavaScript(
        "setPlanet('${widget.planet}', "
        '{yaw:${widget.yaw}, pitch:${widget.pitch}, '
        'zoom:${widget.zoom}, spin:${widget.spin}, '
        'stage:${widget.stageScale}})',
      );
    } else {
      if (old.stageScale != widget.stageScale) {
        _web?.runJavaScript('setStage(${widget.stageScale})');
      }
      if (old.spin != widget.spin) {
        _web?.runJavaScript('setSpin(${widget.spin})');
      }
      // 捏合缩放 → 镜头推进（场景侧自带阻尼平滑）
      if (old.zoom != widget.zoom) {
        _web?.runJavaScript('setZoom(${widget.zoom})');
      }
      // 拖动 → 转星球（场景侧同样带阻尼）
      if (old.yaw != widget.yaw || old.pitch != widget.pitch) {
        _web?.runJavaScript('setRotation(${widget.yaw}, ${widget.pitch})');
      }
    }
    if (!listEquals(old.prewarmPlanets, widget.prewarmPlanets)) {
      _web?.runJavaScript(
        'prewarmPlanets(${jsonEncode(widget.prewarmPlanets)})',
      );
    }
    // 非当前页 或 被大纲页覆盖 → 暂停渲染（多球常驻越用越卡 / 覆盖时省电）
    final was = old.active && old.visible;
    final now = widget.active && widget.visible;
    if (was != now) {
      _web?.runJavaScript(
        now ? 'window.resumeRender?.()' : 'window.pauseRender?.()',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    // 场景页透明底，加载过程本身不可见，无需占位渐变
    // （不能用 Opacity(0) 包平台视图：会延迟其初始化）
    return SizedBox.square(
      dimension: widget.diameter,
      child: web == null
          ? const SizedBox.shrink()
          : IgnorePointer(
              // 手势全部留给 Flutter 层（点击进大纲、长按删除、PageView 翻页）
              child: WebViewWidget(controller: web),
            ),
    );
  }
}
