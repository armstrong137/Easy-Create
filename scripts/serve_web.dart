// 局域网静态服务：手机浏览器体验 Flutter Web 版 App
//
// 手机局域网预览由 scripts/serve_web.ps1 拉起。仅在本机预览请使用 preview_delivery.dart。
import 'dart:io';

/// MIME 表：.wasm 必须精确（drift 的 sqlite3.wasm 走 MIME 校验，
/// 报错的话网页版数据库直接不可用——新建星球会"诞生不了"）
const _mimes = {
  'html': 'text/html; charset=utf-8',
  'js': 'application/javascript',
  'mjs': 'application/javascript',
  'wasm': 'application/wasm',
  'json': 'application/json',
  'css': 'text/css',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'ico': 'image/x-icon',
  'svg': 'image/svg+xml',
  'otf': 'font/otf',
  'ttf': 'font/ttf',
  'woff2': 'font/woff2',
  'frag': 'text/plain',
  'bin': 'application/octet-stream',
};

Future<void> main(List<String> args) =>
    serveWeb(InternetAddress.anyIPv4, args.isNotEmpty ? int.parse(args[0]) : 8788);

Future<void> serveWeb(InternetAddress address, int port) async {
  final root = Directory('build/web').absolute;
  if (!root.existsSync()) {
    stderr.writeln('未找到 ${root.path}，请先 flutter build web');
    exit(1);
  }

  final server = await HttpServer.bind(address, port);
  stdout.writeln('serving ${root.path} on ${address.address}:$port');

  await for (final req in server) {
    final path = req.uri.path == '/' ? '/index.html' : req.uri.path;
    // 防目录穿越：解析后必须仍在 root 之内
    final file = File('${root.path}/$path'.replaceAll('//', '/'));
    final inRoot = file.absolute.path.startsWith(root.path);

    if (!inRoot || !file.existsSync()) {
      req.response.statusCode = HttpStatus.notFound;
    } else {
      final ext = path.split('.').last.toLowerCase();
      req.response.headers.set(
        'Content-Type',
        _mimes[ext] ?? 'application/octet-stream',
      );
      // 改完代码重开页面就要拿到新构建，别让浏览器缓存旧的
      req.response.headers.set('Cache-Control', 'no-store');
      await req.response.addStream(file.openRead());
    }
    await req.response.close();
  }
}
