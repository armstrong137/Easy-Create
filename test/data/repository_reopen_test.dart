import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';

void main() {
  test('关闭并重开文件库，保留作品、章节、长正文、灵感归属和手动顺序', () async {
    final dir = await Directory.systemTemp.createTemp('novel_reopen_');
    addTearDown(() async => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('test.sqlite'));
    final db = AppDatabase.forTesting(NativeDatabase(file));
    final books = NovelRepository(db);
    final cards = InspirationRepository(db);
    final text = '序言\n${'风吹过山林，星光落在湖面。🌌\n' * 10000}终章';
    late final Novel novel;
    late final Chapter chapter;
    late final Section section;
    late final Inspiration draft;
    late final Inspiration note;
    late final Inspiration direct;
    late final Inspiration first;
    late final Inspiration second;
    try {
      novel = (await books.createNovel(title: '无题'))!;
      chapter = await books.createChapter(novelId: novel.id);
      section = await books.createSection(chapterId: chapter.id);
      await books.renameNovel(novel.id, '山间');
      await books.renameChapter(chapter.id, '夜色');
      await books.renameSection(section.id, '风起');
      first = await cards.addInspiration('未定一');
      second = await cards.addInspiration('未定二');
      await cards.reorderCards([second.id, first.id]);
      direct = await cards.addInspiration('章纲');
      await cards.assignToChapter(direct.id, chapter.id);
      draft = await cards.addInspiration('初稿');
      note = await cards.addInspiration('注记');
      await cards.assignToSection(draft.id, section.id);
      await cards.assignToSection(note.id, section.id);
      await cards.reorderCards([draft.id, note.id]);
      await cards.updateContent(draft.id, text);
    } finally {
      await db.close();
    }

    final reopened = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(reopened.close);
    final library = NovelRepository(reopened);
    final saved = InspirationRepository(reopened);
    final book = (await library.watchNovels().first).single;
    final part = (await library.watchChapters(book.id).first).single;
    final page = (await library.watchSections(part.id).first).single;
    expect((book.id, book.title), (novel.id, '山间'));
    expect((part.id, part.title), (chapter.id, '夜色'));
    expect((page.id, page.title), (section.id, '风起'));
    final byChapter = await library.watchChapterInspirations(book.id).first;
    expect(byChapter[part.id]?.single.id, direct.id);
    expect(byChapter[part.id]?.single.content, '章纲');
    final stack = await saved.watchSectionCards(page.id).first;
    expect(stack.map((e) => e.id), [draft.id, note.id]);
    expect(stack.first.content, text);
    final pool = await saved.watchPool().first;
    expect(pool.map((e) => e.id), [second.id, first.id]);
  });
}
