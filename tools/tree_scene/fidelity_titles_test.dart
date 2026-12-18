import 'dart:io';
import 'package:flutter/foundation.dart' show listEquals;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart' show CustomPaint;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_reading_probe.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late IllustratedArtAsset asset;
  setUpAll(() async {
    Future<ByteData> read(String file) async =>
        ByteData.sublistView(await File(file).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    const root =
        'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
    asset = await IllustratedArtAsset.load(
      '$root/tree_fidelity_candidate/tree_art.json',
      read: read,
    );
  });
  tearDownAll(() => asset.dispose());
  test('双牌实绘按席位省略，保留组合字素、短例字及出生时序', () async {
    Future<Uint8List> render(
      Map<String, String> titles, {
      double progress = 1,
    }) async {
      final recorder = ui.PictureRecorder();
      final seats = asset.drawReading(
        ui.Canvas(recorder),
        const ui.Size(360, 744),
        titles: titles,
        growthProgress: {'chapter-b': progress},
        showDetail: false,
      );
      expect(seats.keys, unorderedEquals(['chapter-b', 'section-b']));
      final pic = recorder.endRecording();
      final image = await pic.toImage(360, 744);
      pic.dispose();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return bytes!.buffer.asUint8List();
    }

    for (final slot in ['chapter-b', 'section-b']) {
      final unit = slot == 'chapter-b' ? '章' : '节';
      final first = await render({slot: '第1000$unit'});
      final next = await render({slot: '第1001$unit'});
      expect(listEquals(first, next), isFalse, reason: '$slot 千位编号末位不可省略');
    }
    final defaults = await render({});
    expect(
      await render({'chapter-b': '第二章', 'section-b': '第二节', 'section-a': '隐藏'}),
      defaults,
    );
    final actual = await render({
      'chapter-b': '云e\u0301千山暮雪过长安',
      'section-b': '江海无涯时',
    });
    expect(actual, isNot(defaults));
    expect(
      actual,
      await render({'chapter-b': '云e\u0301千山暮…', 'section-b': '江海无…'}),
    );
    expect(
      actual,
      isNot(await render({'chapter-b': '云e\u0301千山暮', 'section-b': '江海无'})),
    );
    expect(
      await render({'chapter-b': '旧章'}, progress: .9),
      await render({'chapter-b': '新章'}, progress: .9),
    );
  });
  testWidgets('历史窗口复用同一章牌时，标题随真实 ID 切换', (tester) async {
    const titles = {'c1': '归途', 'c2': '故人'};
    Future<Uint8List> draw(String id) async {
      await tester.pumpWidget(
        FidelityReadingProbe(
          asset: asset,
          view: FidelityReadingView.lowerPair,
          onOpen: (_) {},
          allIds: titles.keys.toSet(),
          labelIds: {'chapter-b': id},
          titlesById: titles,
        ),
      );
      final painter = tester
          .widget<CustomPaint>(find.byType(CustomPaint))
          .painter!;
      return (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        painter.paint(ui.Canvas(recorder), const ui.Size(360, 744));
        final pic = recorder.endRecording();
        final image = await pic.toImage(360, 744);
        pic.dispose();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return bytes!.buffer.asUint8List();
      }))!;
    }

    final first = await draw('c1');
    expect(await draw('c2'), isNot(first));
    expect(await draw('c1'), first);
  });
}
