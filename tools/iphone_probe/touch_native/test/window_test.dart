import 'package:flutter_test/flutter_test.dart';
import '../source/book.dart';

void main() {
  test('左窗只保留两席，跨边界浏览历史，点窗内牌不挪位', () {
    final b = Book();
    expect(b.addSection(), isNull);
    expect(b.addChapter(), (1, 0));
    expect(b.chapters.visible, [1]);
    b.addChapter();
    expect(b.chapters.visible, [1, 2]);
    b.addChapter();
    expect(b.chapters.visible, [2, 3]);
    b.chapters.select(2);
    expect(b.chapters.visible, [2, 3]);
    b.chapters.move(-1);
    expect(b.chapters.visible, [1, 2]);
    b.addChapter();
    expect(b.chapters.visible, [3, 4]);
  });
  test('每章各有两席；从另一组滑动仅改变该章的节窗口和焦点', () {
    final b = Book()..addChapter();
    for (var i = 1; i <= 5; i++) {
      expect(b.addSection(), (1, i));
    }
    expect(b.sections!.visible, [4, 5]);
    b.sections!.select(3);
    b.sections!.move(-1);
    expect(b.sections!.visible, [2, 3]);
    b.addChapter();
    expect(b.sections!.visible, isEmpty);
    expect(b.addSection(), (2, 1));
    b.addSection();
    b.addSection();
    expect(b.sections!.visible, [2, 3]);
    b.moveSections(1, -1);
    expect(b.chapters.selected, 1);
    expect(b.sections!.visible, [1, 2]);
    expect(b.sectionsOf(2).visible, [2, 3]);
    expect(b.sectionsOf(2).selected, 3);
    b.moveSections(2, -1);
    expect(b.sections!.selected, 2);
    expect(b.sections!.visible, [2, 3]);
    expect(b.sectionsOf(1).selected, 1);
  });
  test('删除后的筛选、邻席与正文标识保持独立', () {
    final b = Book()
      ..addChapter()
      ..addSection()
      ..addSection()
      ..addChapter()
      ..addSection();
    b.remove((1, 1));
    expect(b.chapters.selected, 2);
    expect(b.sections!.visible, [1]);
    b.moveSections(1, 0);
    expect(b.sections!.selected, 2);
    b.remove((1, 2));
    expect(b.sections!.selected, 0);
    expect(b.addSection(), (1, 3));
    b.remove((1, 0));
    expect(b.chapters.selected, 2);
    expect(b.sections!.visible, [1]);
    b.remove((2, 0));
    expect(b.placements, isEmpty);
    expect(b.addChapter(), (3, 0));
    expect(b.sections!.visible, isEmpty);
  });
}
