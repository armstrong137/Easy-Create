# 纯底色对照复跑

在仓库根目录 PowerShell 中运行。先按本版说明准备独立复验工程和 report.json。使用空白供体关闭纹理残差，再逐像素恢复实际高清页遮罩。两次导出只切换采样核。临时测试用以下 Dart 内容存到 tools/tree_scene/_probe65_test.dart 后运行 flutter test --no-pub -r expanded tools/tree_scene/_probe65_test.dart，读出 build/qa/before65/control.json。

~~~powershell
$target="build/qa/fidelity-execution-baseline/wide-rest-review/project";$bundle="tree_fidelity_candidate";$s="tools/tree_scene/scripts/export-fidelity-reference-layers.mjs";$out="build/qa/wide-rest";$prev="build/qa/before65"
New-Item -ItemType Directory -Force $prev|Out-Null
Copy-Item "$out/report.json","$target/$bundle/tree_soil.json" $prev
foreach($label in 'bilinear-','cubic-'){
@'
const fs=require('fs'),{PNG}=require('./tools/tree_scene/node_modules/pngjs'),[s,dir,prev,label]=process.argv.slice(2);
(async()=>{const {readingTrunkDetail}=await import('./'+s),master=PNG.sync.read(fs.readFileSync(dir+'/master.png')),m=JSON.parse(fs.readFileSync(prev+'/tree_soil.json'));
for(const {id,rect} of m.readingDetail){
let {path}=m.pages.find(p=>p.id===id);if(!path.startsWith('wide-')&&!['low-right-grain','trunk-bridge'].includes(id))continue;
const original=PNG.sync.read(fs.readFileSync(dir+'/'+path)),{width,height}=original,flat=new PNG({width,height});flat.data.fill(255);
readingTrunkDetail(master,flat,rect,[width,height],(_,data)=>{let out=PNG.sync.read(data);
for(let i=3;i<out.data.length;i+=4){if(original.data[i]&&!out.data[i])throw Error(id);out.data[i]=original.data[i]}
fs.writeFileSync(prev+'/'+label+path,PNG.sync.write(out));},id,null,label==='cubic-');
}})()
'@|node - $s "$target/$bundle" $prev  $label
}
~~~

~~~dart
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('五页固定遮罩下的纯底色复验', () async {
    const prev = 'build/qa/before65',
        root =
            'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    final manifest = jsonDecode(
          File('$prev/tree_soil.json').readAsStringSync(),
        ),
        report = jsonDecode(File('$prev/report.json').readAsStringSync());
    Future<Image> load(String f) async {
      final codec = await instantiateImageCodec(File(f).readAsBytesSync());
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(img.dispose);
      return img;
    }

    final tree = await load('$root/master.png');
    final measures = {};
    for (final label in ['bilinear-', 'cubic-']) {
      final pages = <(Image, Rect)>[];
      for (final tile in manifest['readingDetail']) {
        final p = manifest['pages'].firstWhere(
          (p) => p['id'] == tile['id'],
        )['path'];
        final file = '$prev/$label$p';
        if (!File(file).existsSync()) continue;
        final a = (tile['rect'] as List)
            .cast<num>()
            .map((x) => x.toDouble())
            .toList();
        pages.add((await load(file), Rect.fromLTWH(a[0], a[1], a[2], a[3])));
      }
      expect(pages.length, 5);
      for (final width in [360, 430, 900]) {
        final r = report['$width-3x-near'];
        Future<Uint8List> paint(bool detail) async {
          final rec = PictureRecorder(),
              c = Canvas(rec)
                ..transform(
                  Float64List.fromList((r['matrix'] as List).cast<double>()),
                );
          c.drawImage(
            tree,
            Offset.zero,
            Paint()..filterQuality = FilterQuality.high,
          );
          if (detail)
            for (final (page, rect) in pages)
              c.drawImageRect(
                page,
                Rect.fromLTWH(
                  0,
                  0,
                  page.width.toDouble(),
                  page.height.toDouble(),
                ),
                rect,
                Paint()
                  ..filterQuality = FilterQuality.low
                  ..blendMode = BlendMode.srcATop,
              );
          final pic = rec.endRecording(),
              img = await pic.toImage(r['size'][0], r['size'][1]);
          pic.dispose();
          final data = (await img.toByteData())!.buffer.asUint8List();
          img.dispose();
          return data;
        }

        final a = await paint(false), b = await paint(true);
        int peak = 0, above = 0, total = 0;
        for (int i = 0; i < a.length; i += 4) {
          if (a[i + 3] < 248) continue;
          int e = 0;
          for (int j = 0; j < 3; j++) {
            final d = (a[i + j] - b[i + j]).abs();
            if (d > e) e = d;
          }
          if (e > peak) peak = e;
          if (e > 2) above++;
          total += e;
        }
        measures['$label$width'] = {
          'peak': peak,
          'above2': above,
          'sum': total,
        };
      }
    }
    File('$prev/control.json').writeAsStringSync(jsonEncode(measures));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
~~~
