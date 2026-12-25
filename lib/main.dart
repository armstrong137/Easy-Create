import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_keys.dart';
import 'core/content_font.dart';
import 'core/startup_focus_binding.dart';
import 'data/database/app_database.dart';
import 'data/providers.dart';
import 'presentation/nightfall/voyage.dart';
import 'presentation/home/home_page.dart';
import 'presentation/outline/magic_carpet.dart' show CarpetOverlay;
import 'presentation/shared/quick_capture/capture_button_prefs.dart';
import 'presentation/shared/quick_capture/quick_capture_layer.dart';

Future<void> main() => runWithLibrary(const NightApp(classic: NovelApp()));

Future<void> runWithLibrary(Widget app) async {
  if (kIsWeb) {
    StartupWidgetsBinding();
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
  await _openLibrary(app);
}

Future<void> _openLibrary(Widget app) async {
  final SharedPreferences prefs;
  final AppDatabase? database;
  try {
    prefs = await SharedPreferences.getInstance();
    database = kIsWeb ? await AppDatabase.openWeb() : null;
  } catch (_) {
    // 同时禁用主页、速记和卷轴，避免在无法保存的环境里接受稿件。
    var retrying = false;
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: appFontFamily,
          fontFamilyFallback: brandFallback,
        ),
        home: Scaffold(
          backgroundColor: const Color(0xff101b25),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '暂时无法打开本地书库',
                    style: TextStyle(color: Colors.white, fontSize: 21),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    kIsWeb
                        ? '请允许此网站使用本地存储后重试。为保护已有作品，请勿清除网站数据。'
                        : '请检查设备存储空间后重试。请勿清除应用数据。',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, height: 1.6),
                  ),
                  const SizedBox(height: 22),
                  StatefulBuilder(
                    builder: (context, refresh) => FilledButton(
                      onPressed: retrying
                          ? null
                          : () {
                              refresh(() => retrying = true);
                              _openLibrary(app);
                            },
                      child: Text(retrying ? '正在打开…' : '重新打开书库'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        if (database case final db?)
          appDatabaseProvider.overrideWith((ref) {
            ref.onDispose(db.close);
            return db;
          }),
      ],
      child: app,
    ),
  );
}

/// App 根组件：全局速记层覆盖在所有页面之上
class NovelApp extends ConsumerStatefulWidget {
  const NovelApp({super.key, this.home = const HomePage(), this.captureFace});

  final Widget home;
  final Widget? captureFace;

  @override
  ConsumerState<NovelApp> createState() => _NovelAppState();
}

class _NovelAppState extends ConsumerState<NovelApp> {
  /// 弹出层感知：对话框/菜单弹出时速记按钮自动让位
  late final ModalAwareObserver _modalObserver = ModalAwareObserver(ref);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Easy Create',
      navigatorKey: rootNavigatorKey,
      navigatorObservers: [_modalObserver],
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff244e43),
          primary: const Color(0xff244e43),
          surface: const Color(0xfffaf6ec),
          onSurface: const Color(0xff332e23),
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: Color(0xff244e43),
          selectionColor: Color(0x3864947e),
          selectionHandleColor: Color(0xff244e43),
        ),
        useMaterial3: true,
        fontFamily: appFontFamily,
        fontFamilyFallback: brandFallback,
      ),
      // 用 builder 把全局魔毯与速记双按钮叠在 Navigator 之上
      // → 任何界面可速记、随时打开灵感魔毯
      builder: (context, child) => QuickCaptureLayer(
        buttonFace: widget.captureFace,
        child: CarpetOverlay(child: child!),
      ),
      home: widget.home,
    );
  }
}
