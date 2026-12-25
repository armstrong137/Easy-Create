import 'package:novel_app/main.dart' as app;
import 'package:novel_app/presentation/nightfall/voyage.dart';
import 'main.dart' show TouchApp;

Future<void> main() =>
    app.runWithLibrary(const NightApp(classic: TouchApp.library()));
