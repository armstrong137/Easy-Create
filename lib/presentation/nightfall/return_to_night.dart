import 'package:flutter/widgets.dart';

/// 只在从夜航进入经典书架时提供返回入口。
class ReturnToNight extends InheritedWidget {
  const ReturnToNight({super.key, required this.leave, required super.child});
  final VoidCallback leave;
  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReturnToNight>()?.leave;
  @override
  bool updateShouldNotify(ReturnToNight oldWidget) => oldWidget.leave != leave;
}
