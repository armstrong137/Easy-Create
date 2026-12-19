import 'dart:io';

import 'serve_web.dart' show serveWeb;

/// 本机复验使用固定来源，重启后仍能读取原浏览器的作品。
Future<void> main(List<String> args) => serveWeb(
  InternetAddress.loopbackIPv4,
  args.isEmpty ? 18942 : int.parse(args.first),
);
