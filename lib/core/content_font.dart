import 'package:flutter/widgets.dart';

/// 宋体保留汉字、数字和标点，拉丁字母交由原版品牌字体绘制。
const appFontFamily = 'EasyCreateChapter';
const brandFallback = ['EasyCreateBrand'];

// 延续原来星球名称和环绕文字的字距。
final _han = RegExp(r'[\u3000-\u303f\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]');
final _latin = RegExp(r'\p{Script=Latin}', unicode: true);

bool contentUsesBrandFont(String text) =>
    _latin.hasMatch(text) && !_han.hasMatch(text);

String? contentFontFamily(String text) =>
    contentUsesBrandFont(text) ? 'EasyCreateBrand' : null;

/// 两行预览保留命中位置前四个完整字符。只截取展示值，编辑和拖动仍用原稿。
String contentExcerpt(String text, String query) {
  final term = query.trim();
  if (term.isEmpty) return text;
  final match = RegExp(
    RegExp.escape(term),
    caseSensitive: false,
    unicode: true,
  ).firstMatch(text);
  if (match == null || match.start == 0) return text;
  final prefix = text.substring(0, match.start);
  final before = prefix.characters.takeLast(4).toString();
  if (before == prefix) return text;
  return '…$before${text.substring(match.start)}';
}

TextStyle contentTextStyle({
  required String text,
  required double fontSize,
  Color? color,
  FontWeight? fontWeight,
  double? height,
  double? letterSpacing,
  List<Shadow>? shadows,
}) {
  final latin = contentUsesBrandFont(text);
  return TextStyle(
    fontFamily: latin ? 'EasyCreateBrand' : appFontFamily,
    fontFamilyFallback: latin ? const [appFontFamily] : brandFallback,
    fontStyle: latin ? FontStyle.italic : FontStyle.normal,
    fontSize: fontSize,
    fontWeight: fontWeight ?? FontWeight.w600,
    height: height,
    letterSpacing: letterSpacing ?? (latin ? 0.4 : 1.0),
    color: color,
    shadows: shadows,
  );
}
