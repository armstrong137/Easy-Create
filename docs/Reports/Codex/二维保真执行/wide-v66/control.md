# 四页底色复验

完成本版高清导出和四牌实绘后，在仓库根目录执行以下 PowerShell。标准导出中保留了四张旧页，和 V65 对应文件哈希相同。用等亮度供体等价的零残差逐页生成纯底色。下方 Flutter 测试保存为 tools/tree_scene/_probe66_test.dart 后，运行 flutter test --no-pub -r expanded tools/tree_scene/_probe66_test.dart。结果写入 build/qa/before66/control.json。

~~~powershell
$r='build/qa/fidelity-execution-baseline/wide-rest-review'
$target="$r/project"
$bundle='tree_fidelity_candidate'
$prev='build/qa/before66'
$s='tools/tree_scene/scripts/export-fidelity-reference-layers.mjs'
New-Item -ItemType Directory -Force $prev|Out-Null
Copy-Item build/qa/wide-rest/report.json $prev
Copy-Item "$r/export/$bundle/tree_art.json" "$prev/tree_soil.json"
$manifest=Get-Content "$prev/tree_soil.json" -Raw|ConvertFrom-Json
foreach($p in $manifest.pages){
  if($p.id -in $manifest.readingDetail.id){Copy-Item "$r/export/$bundle/$($p.path)" $prev}
}
@'
const fs=require('fs'),{PNG}=require('./tools/tree_scene/node_modules/pngjs'),[s,dir,prev]=process.argv.slice(2);
(async()=>{const {sample,rebaseRootDetail}=await import('./'+s),master=PNG.sync.read(fs.readFileSync(dir+'/master.png')),m=JSON.parse(fs.readFileSync(prev+'/tree_soil.json'));
for(const {id,rect} of m.readingDetail){
const {path}=m.pages.find(p=>p.id===id);if(!id.includes('root')&&!id.includes('lower-trunk'))continue;
const flat=PNG.sync.read(fs.readFileSync(prev+'/'+path)),{width,height}=flat,[x0,y0,w,h]=rect;
for(let y=0;y<height;y++)for(let x=0;x<width;x++){const i=(y*width+x)*4;if(flat.data[i+3])for(let j=0;j<3;j++)flat.data[i+j]=Math.round(sample(master,x0+(x+.5)*w/width-.5,y0+(y+.5)*h/height-.5,j))}
fs.writeFileSync(prev+'/bilinear-'+path,PNG.sync.write(flat));rebaseRootDetail(master,flat,rect);fs.writeFileSync(prev+'/cubic-'+path,PNG.sync.write(flat));
}})()
'@|node - $s "$target/$bundle" $prev
@'
const fs=require('fs'),{PNG}=require('./tools/tree_scene/node_modules/pngjs'),[dir,prev]=process.argv.slice(2);let r={};
for(const name of fs.readdirSync(prev).filter(x=>x.startsWith('cubic-'))){
const file=name.slice(6),read=p=>PNG.sync.read(fs.readFileSync(p)).data,old=read(prev+'/'+file),flat=read(prev+'/bilinear-'+file),newFlat=read(prev+'/'+name),now=read(dir+'/wide-'+file);
let visible=0,clipped=0,wrong=0;
for(let i=0;i<old.length;i+=4)if(old[i+3]){
visible++;let clip=false;
for(let c=i;c<i+3;c++){
const v=old[c]-flat[c]+newFlat[c];if(v<0||v>255)clip=true;
if(now[c]!==Math.min(255,Math.max(0,v)))wrong++;
}clipped+=clip}
r[file]={visible,clipped,wrong};
}
console.log(JSON.stringify(r))
'@|node - "$target/$bundle" $prev |Tee-Object build/qa/residual66b.json
~~~

~~~dart
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('四页固定遮罩下的纯底色复验', () async {
    const prev = 'build/qa/before66',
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
      expect(pages.length, 4);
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
