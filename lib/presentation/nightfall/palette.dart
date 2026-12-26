import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// 同一界面中的纸张、系统分组底和控件区分层显示。
class Folio {
  const Folio(this.dark);
  factory Folio.of(BuildContext context) =>
      Folio(Theme.of(context).brightness == Brightness.dark);
  final bool dark;
  Color get bg => dark ? const Color(0xff09090b) : const Color(0xfff2f2f7);
  Color get paper => dark ? const Color(0xff1c1c1e) : Colors.white;
  Color get ink => dark ? const Color(0xfff5f5f7) : const Color(0xff171719);
  Color get secondary =>
      dark ? const Color(0xffababaf) : const Color(0xff69696f);
  Color get line => dark ? const Color(0xff414145) : const Color(0xffd6d6db);
  Color get tint => dark ? const Color(0xff54a6ff) : const Color(0xff006be5);
  Color get wash => dark ? const Color(0xff2c2c2e) : const Color(0xffededf1);

  ThemeData get theme {
    final brightness = dark ? Brightness.dark : Brightness.light;
    const webLabel = TextStyle(
      fontFamily: 'FolioSans',
      fontFamilyFallback: ['EasyCreateChapter'],
      fontSize: 17,
      inherit: false,
    );
    return ThemeData(
      brightness: brightness,
      platform: TargetPlatform.iOS,
      fontFamily: kIsWeb ? 'FolioSans' : null,
      fontFamilyFallback: kIsWeb ? const ['EasyCreateChapter'] : null,
      colorScheme: ColorScheme.fromSeed(
        seedColor: tint,
        brightness: brightness,
        primary: tint,
        onPrimary: Colors.white,
        surface: paper,
        onSurface: ink,
        onSurfaceVariant: secondary,
        outlineVariant: line,
        surfaceTint: Colors.transparent,
      ),
      scaffoldBackgroundColor: bg,
      dividerColor: line,
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: tint,
        textTheme: kIsWeb
            ? CupertinoTextThemeData(
                primaryColor: tint,
                textStyle: webLabel.copyWith(color: ink),
                actionTextStyle: webLabel.copyWith(color: tint),
                actionSmallTextStyle: webLabel.copyWith(
                  fontSize: 15,
                  color: tint,
                ),
              )
            : null,
      ),
      splashFactory: NoSplash.splashFactory,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tint,
        selectionColor: tint.withValues(alpha: .19),
        selectionHandleColor: tint,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: paper,
        modalBackgroundColor: paper,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        surfaceTintColor: Colors.transparent,
        dragHandleColor: line,
        showDragHandle: true,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {TargetPlatform.iOS: CupertinoPageTransitionsBuilder()},
      ),
    );
  }
}
