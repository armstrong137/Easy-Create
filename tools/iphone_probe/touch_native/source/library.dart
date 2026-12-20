import 'package:novel_app/main.dart' as app;
import 'main.dart' show TouchApp;

// 仅供独立安装的完整业务复验，默认应用保持原入口。
Future<void> main() => app.runWithLibrary(const TouchApp.library());
