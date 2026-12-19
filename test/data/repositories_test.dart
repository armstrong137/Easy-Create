import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';

/// 数据层单元测试：验证大纲结构 CRUD 与灵感生命周期定稿规则
void main() {
  late AppDatabase db;
  late NovelRepository novelRepo;
  late InspirationRepository inspirationRepo;

  setUp(() {
    // 每个用例独立的内存数据库，互不污染
    db = AppDatabase.forTesting(NativeDatabase.memory());
    novelRepo = NovelRepository(db);
    inspirationRepo = InspirationRepository(db);
  });

  tearDown(() async => db.close());

  // 建一条 小说→章→节 链路，返回节 id（灵感测试的挂靠点）
  Future<int> createSectionChain() async {
    final novel = (await novelRepo.createNovel(title: '测试小说'))!;
    final chapter = await novelRepo.createChapter(
      novelId: novel.id,
      title: '第一章',
    );
    final section = await novelRepo.createSection(
      chapterId: chapter.id,
      title: '第一节',
    );
    return section.id;
  }

  test('已删除的小节无法保存标题', () async {
    final id = await createSectionChain();
    await novelRepo.deleteSection(id);
    await expectLater(novelRepo.renameSection(id, '新标题'), throwsStateError);
  });

  test('书章节过期改名均保留先前提交，同一目标名称可重复确认', () async {
    final book = (await novelRepo.createNovel(title: '原名'))!;
    final chapter = await novelRepo.createChapter(novelId: book.id, title: '原名');
    final section = await novelRepo.createSection(chapterId: chapter.id, title: '原名');
    for (final write in <Future<void> Function(String)>[
      (title) => novelRepo.renameNovel(book.id, title, expectedTitle: '原名'),
      (title) => novelRepo.renameChapter(chapter.id, title, expectedTitle: '原名'),
      (title) => novelRepo.renameSection(section.id, title, expectedTitle: '原名'),
    ]) {
      await write('先保存');
      await expectLater(write('迟到提交'), throwsStateError);
      await write('先保存');
    }
    expect((await novelRepo.watchNovels().first).single.title, '先保存');
    expect((await novelRepo.watchChapters(book.id).first).single.title, '先保存');
    expect((await novelRepo.watchSections(chapter.id).first).single.title, '先保存');
  });

  test('已删除的书与章无法保存标题', () async {
    final novel = (await novelRepo.createNovel(title: '旧书名'))!;
    final chapter = await novelRepo.createChapter(novelId: novel.id);
    await novelRepo.deleteNovel(novel.id);
    await expectLater(novelRepo.renameNovel(novel.id, '新书名'), throwsStateError);
    await expectLater(
      novelRepo.renameChapter(chapter.id, '新章名'),
      throwsStateError,
    );
  });

  test('已删除的卡片无法保存正文', () async {
    final card = await inspirationRepo.addInspiration('旧正文');
    await inspirationRepo.deleteForever(card.id);
    await expectLater(
      inspirationRepo.updateContent(card.id, '新正文'),
      throwsStateError,
    );
  });

  test('过期拖放不能把已归属章节的灵感重挂到别处', () async {
    final section = await createSectionChain();
    final chapter = (await db.select(db.chapters).getSingle()).id;
    final card = await inspirationRepo.addInspiration('甲稿');
    await inspirationRepo.assignToChapter(card.id, chapter);
    await expectLater(
      inspirationRepo.assignToSection(card.id, section),
      throwsStateError,
    );
    final saved = await db.select(db.inspirations).getSingle();
    expect(saved.chapterId, chapter);
    expect(saved.sectionId, isNull);
  });

  test('旧编辑器不能撤销新归属，也不能覆盖另一份新稿', () async {
    final section = await createSectionChain();
    final chapter = (await db.select(db.chapters).getSingle()).id;
    final card = await inspirationRepo.addInspiration('初稿');
    await inspirationRepo.assignToSection(card.id, section);
    final old = await db.select(db.inspirations).getSingle();
    await inspirationRepo.removeFromSection(card.id, from: old);
    await inspirationRepo.assignToChapter(card.id, chapter);
    await inspirationRepo.updateContent(
      card.id,
      '另一页新稿',
      expectedContent: '初稿',
    );
    await expectLater(
      inspirationRepo.removeFromSection(card.id, from: old),
      throwsStateError,
    );
    await expectLater(
      inspirationRepo.updateContent(card.id, '旧页改稿', expectedContent: '初稿'),
      throwsStateError,
    );
    final saved = await db.select(db.inspirations).getSingle();
    expect(saved.chapterId, chapter);
    expect(saved.content, '另一页新稿');
    expect(await inspirationRepo.watchPool().first, isEmpty);
  });

  group('星球纹理循环与数量上限', () {
    test('前五颗依次 earth→saturn，第六颗起五个一组循环（不复制上一颗）', () async {
      const expected = [
        'earth', 'mars', 'jupiter', 'venus', 'saturn', // 1~5
        'earth', 'mars', 'jupiter', // 6~8：循环重复，第 6 颗回 earth
      ];
      final planets = <String>[];
      for (var i = 0; i < expected.length; i++) {
        final n = (await novelRepo.createNovel(title: '星球$i'))!;
        planets.add(n.planet);
      }
      expect(planets, expected);
    });

    test('最多 30 颗：第 31 次创建返回 null，不入库', () async {
      for (var i = 0; i < 30; i++) {
        expect(await novelRepo.createNovel(title: '第$i颗'), isNotNull);
      }
      expect(await novelRepo.novelCount(), 30);
      final overflow = await novelRepo.createNovel(title: '第31颗');
      expect(overflow, isNull, reason: '达到 30 上限后不再创建');
      expect(await novelRepo.novelCount(), 30, reason: '数量仍为 30');
    });
  });

  group('大纲结构 CRUD', () {
    test('创建小说/章/节，sort_order 依次递增', () async {
      final n1 = (await novelRepo.createNovel(title: '甲'))!;
      final n2 = (await novelRepo.createNovel(title: '乙'))!;
      expect(n1.sortOrder, 0);
      expect(n2.sortOrder, 1);

      final c1 = await novelRepo.createChapter(novelId: n1.id, title: '引子');
      final c2 = await novelRepo.createChapter(novelId: n1.id, title: '第一章');
      // 另一部小说的章序号独立计数
      final cOther = await novelRepo.createChapter(
        novelId: n2.id,
        title: '第一章',
      );
      expect([c1.sortOrder, c2.sortOrder], [0, 1]);
      expect(cOther.sortOrder, 0);

      final s1 = await novelRepo.createSection(chapterId: c1.id, title: '一');
      final s2 = await novelRepo.createSection(chapterId: c1.id, title: '二');
      expect([s1.sortOrder, s2.sortOrder], [0, 1]);
    });

    test('并发建章：sort_order 与默认名互不重复（原子事务防连点竞态）', () async {
      final novel = (await novelRepo.createNovel(title: '书'))!;
      // 同时（不 await）发起 5 次建章，模拟快速连点/生长动画期间再点。
      // 修复前"读 max→插入"非原子，5 次会读到同一 max、产生重复 sort_order 与重名。
      final results = await Future.wait([
        for (var i = 0; i < 5; i++) novelRepo.createChapter(novelId: novel.id),
      ]);

      final orders = results.map((c) => c.sortOrder).toList()..sort();
      expect(orders, [0, 1, 2, 3, 4], reason: 'sort_order 连续且唯一');
      final titles = results.map((c) => c.title).toSet();
      expect(titles.length, 5, reason: '5 章标题互不重复（无两个第一章）');
      expect(titles, containsAll(['引子', '第一章', '第二章', '第三章', '第四章']));
    });

    test('省略标题时按新序号自动命名（引子 → 第一章 …；节 第一节 …）', () async {
      final novel = (await novelRepo.createNovel(title: '书'))!;
      final c0 = await novelRepo.createChapter(novelId: novel.id);
      final c1 = await novelRepo.createChapter(novelId: novel.id);
      expect([c0.title, c1.title], ['引子', '第一章']);

      final s0 = await novelRepo.createSection(chapterId: c1.id);
      final s1 = await novelRepo.createSection(chapterId: c1.id);
      expect([s0.title, s1.title], ['第一节', '第二节']);
    });

    test('重命名小说/章/节生效', () async {
      final novel = (await novelRepo.createNovel(title: '旧名'))!;
      await novelRepo.renameNovel(novel.id, '新名');
      final novels = await novelRepo.watchNovels().first;
      expect(novels.single.title, '新名');
    });

    test('删除小说级联删除其下章与节', () async {
      final sectionId = await createSectionChain();
      final novels = await novelRepo.watchNovels().first;
      await novelRepo.deleteNovel(novels.single.id);

      final chapters = await db.select(db.chapters).get();
      final sections = await db.select(db.sections).get();
      expect(chapters, isEmpty, reason: '删小说应级联删章');
      expect(sections, isEmpty, reason: '删小说应级联删节，节 $sectionId 应消失');
    });
  });

  group('创作能量计数（首页转速/亮度数据源）', () {
    test('新小说创作量为 0；章节与挂靠灵感累加；魔毯灵感不计入', () async {
      final novel = (await novelRepo.createNovel(title: '书'))!;
      expect(await novelRepo.watchCreativeCount(novel.id).first, 0);

      final chapter = await novelRepo.createChapter(
        novelId: novel.id,
        title: '一章',
      );
      final section = await novelRepo.createSection(
        chapterId: chapter.id,
        title: '一节',
      );
      expect(
        await novelRepo.watchCreativeCount(novel.id).first,
        2,
        reason: '1 章 + 1 节',
      );

      final insp = await inspirationRepo.addInspiration('灵感');
      expect(
        await novelRepo.watchCreativeCount(novel.id).first,
        2,
        reason: '魔毯灵感不归属任何小说',
      );

      await inspirationRepo.assignToSection(insp.id, section.id);
      expect(
        await novelRepo.watchCreativeCount(novel.id).first,
        3,
        reason: '挂入小节后计入该小说',
      );
    });
  });

  group('全局创作量（宇宙演化速度数据源）', () {
    test('所有星球的章+节+灵感总数（含魔毯中的灵感）', () async {
      expect(await novelRepo.watchGlobalCreativeCount().first, 0);

      // 两本小说：共 2 章 + 1 节
      final n1 = (await novelRepo.createNovel(title: '甲'))!;
      final n2 = (await novelRepo.createNovel(title: '乙'))!;
      final c1 = await novelRepo.createChapter(novelId: n1.id, title: '一');
      await novelRepo.createChapter(novelId: n2.id, title: '一');
      final s1 = await novelRepo.createSection(chapterId: c1.id, title: '节');

      // 灵感：1 条挂小节 + 1 条留在魔毯（全局口径都计入）
      final a = await inspirationRepo.addInspiration('挂靠的');
      await inspirationRepo.assignToSection(a.id, s1.id);
      await inspirationRepo.addInspiration('魔毯里的');

      expect(
        await novelRepo.watchGlobalCreativeCount().first,
        2 + 1 + 2,
        reason: '2 章 + 1 节 + 2 灵感（跨小说、含魔毯）',
      );
    });
  });

  group('卡堆重排序（阶段六·3）', () {
    test('reorderCards 按新顺序重写 card_order', () async {
      final sectionId = await createSectionChain();
      final a = await inspirationRepo.addInspiration('A');
      final b = await inspirationRepo.addInspiration('B');
      final c = await inspirationRepo.addInspiration('C');
      await inspirationRepo.assignToSection(a.id, sectionId);
      await inspirationRepo.assignToSection(b.id, sectionId);
      await inspirationRepo.assignToSection(c.id, sectionId);

      // 原顺序 A,B,C → 重排为 C,A,B
      await inspirationRepo.reorderCards([c.id, a.id, b.id]);

      final cards = await inspirationRepo.watchSectionCards(sectionId).first;
      expect(cards.map((e) => e.content).toList(), ['C', 'A', 'B']);
      expect(cards.map((e) => e.cardOrder).toList(), [0, 1, 2]);
    });
  });

  group('灵感生命周期（用户定稿四规则）', () {
    test('规则一：新灵感入池，section_id 为 NULL', () async {
      final insp = await inspirationRepo.addInspiration('一个灵感');
      expect(insp.sectionId, isNull);

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.single.content, '一个灵感');
    });

    test('魔毯按创建先后排序，最早的在最上（用户定稿：灵感一在顶）', () async {
      final t = DateTime(2026, 7, 1);
      await inspirationRepo.addInspiration('最早', createdAt: t);
      await inspirationRepo.addInspiration(
        '中间',
        createdAt: t.add(const Duration(minutes: 1)),
      );
      await inspirationRepo.addInspiration(
        '最新',
        createdAt: t.add(const Duration(minutes: 2)),
      );

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.map((e) => e.content).toList(), ['最早', '中间', '最新']);
    });

    test('魔毯内重排：reorderCards 重写池序并持久生效', () async {
      final a = await inspirationRepo.addInspiration('A');
      final b = await inspirationRepo.addInspiration('B');
      final c = await inspirationRepo.addInspiration('C');

      await inspirationRepo.reorderCards([c.id, a.id, b.id]);

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.map((e) => e.content).toList(), ['C', 'A', 'B']);

      // 重排后新速记的灵感仍排在末尾（card_order 接最大值）
      await inspirationRepo.addInspiration('D');
      final pool2 = await inspirationRepo.watchPool().first;
      expect(pool2.map((e) => e.content).toList(), ['C', 'A', 'B', 'D']);
    });

    test('规则二：拖入小节后从魔毯消失，最新拖入排最前（当前展示卡）', () async {
      final sectionId = await createSectionChain();
      final a = await inspirationRepo.addInspiration('灵感A');
      final b = await inspirationRepo.addInspiration('灵感B');

      await inspirationRepo.assignToSection(a.id, sectionId);
      await inspirationRepo.assignToSection(b.id, sectionId);

      final pool = await inspirationRepo.watchPool().first;
      expect(pool, isEmpty, reason: '拖入后应从魔毯消失');

      // 用户定稿：新拖入的成为卡包第一张（当前展示），故 B 在前
      final cards = await inspirationRepo.watchSectionCards(sectionId).first;
      expect(cards.map((e) => e.content).toList(), ['灵感B', '灵感A']);
      expect(cards.first.content, '灵感B', reason: '最后拖入的排第一 = 当前展示');
    });

    test('规则三：从小节删卡放回魔毯，排到魔毯顶部（核心用例）', () async {
      final sectionId = await createSectionChain();
      final t = DateTime(2026, 7, 1);
      await inspirationRepo.addInspiration('最早', createdAt: t);
      final mid = await inspirationRepo.addInspiration(
        '中间',
        createdAt: t.add(const Duration(minutes: 1)),
      );
      await inspirationRepo.addInspiration(
        '最新',
        createdAt: t.add(const Duration(minutes: 2)),
      );

      // “中间”拖入小节再放回：刚发生改动的放第一（用户定稿），
      // 方便用户马上处理刚放回的灵感
      await inspirationRepo.assignToSection(mid.id, sectionId);
      await inspirationRepo.removeFromSection(mid.id);

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.map((e) => e.content).toList(), [
        '中间',
        '最早',
        '最新',
      ], reason: '放回的灵感排到魔毯顶部');
    });

    test('规则四：在魔毯删除是真删，不可恢复', () async {
      final insp = await inspirationRepo.addInspiration('要删的');
      await inspirationRepo.deleteForever(insp.id);

      final all = await db.select(db.inspirations).get();
      expect(all, isEmpty, reason: '真删后表中无残留行');
    });

    test('魔毯旧删除请求不能真删已挂章或挂节的灵感', () async {
      final sectionId = await createSectionChain();
      final chapter = await db.select(db.chapters).getSingle();
      final direct = await inspirationRepo.addInspiration('章稿');
      final nested = await inspirationRepo.addInspiration('节稿');
      await inspirationRepo.assignToChapter(direct.id, chapter.id);
      await inspirationRepo.assignToSection(nested.id, sectionId);

      await inspirationRepo.deleteForever(direct.id);
      await inspirationRepo.deleteForever(nested.id);

      final byChapter = await novelRepo
          .watchChapterInspirations(chapter.novelId)
          .first;
      final cards = await inspirationRepo.watchSectionCards(sectionId).first;
      expect(byChapter[chapter.id]?.single.content, '章稿');
      expect(cards.single.content, '节稿');
      expect(await inspirationRepo.watchPool().first, isEmpty);
    });

    test('删章归还章稿和节稿，其他书的同名章不受影响', () async {
      final sectionId = await createSectionChain();
      final chapter = await db.select(db.chapters).getSingle();
      final other = (await novelRepo.createNovel(title: '另一本'))!;
      final kept = await novelRepo.createChapter(
        novelId: other.id,
        title: chapter.title,
      );
      final direct = await inspirationRepo.addInspiration('章稿');
      final nested = await inspirationRepo.addInspiration('节稿');
      final separate = await inspirationRepo.addInspiration('另一本的章稿');
      await inspirationRepo.assignToChapter(direct.id, chapter.id);
      await inspirationRepo.assignToSection(nested.id, sectionId);
      await inspirationRepo.assignToChapter(separate.id, kept.id);

      await novelRepo.deleteChapter(chapter.id);

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.map((e) => e.id), unorderedEquals([direct.id, nested.id]));
      expect(
        await novelRepo.watchChapterInspirations(chapter.novelId).first,
        isEmpty,
      );
      final remaining = await novelRepo
          .watchChapterInspirations(other.id)
          .first;
      expect(remaining[kept.id]?.single.id, separate.id);
    });

    test('删除小节时其下灵感放回魔毯（不陪葬）', () async {
      final sectionId = await createSectionChain();
      final insp = await inspirationRepo.addInspiration('挂在节上');
      await inspirationRepo.assignToSection(insp.id, sectionId);

      await novelRepo.deleteSection(sectionId);

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.single.content, '挂在节上', reason: '删节后灵感应回魔毯而非被删');
    });

    test('删除整部小说时，挂在其小节下的灵感也放回魔毯', () async {
      final sectionId = await createSectionChain();
      final insp = await inspirationRepo.addInspiration('挂在节上');
      await inspirationRepo.assignToSection(insp.id, sectionId);

      final novels = await novelRepo.watchNovels().first;
      await novelRepo.deleteNovel(novels.single.id);

      final pool = await inspirationRepo.watchPool().first;
      expect(
        pool.single.content,
        '挂在节上',
        reason: '级联删除链（小说→章→节）末端触发 set null，灵感存活',
      );
    });

    test('编辑魔毯中的灵感 → 跳到池顶部（用户定稿：刚改动的放第一）', () async {
      final t = DateTime(2026, 7, 1);
      await inspirationRepo.addInspiration('第一条', createdAt: t);
      final second = await inspirationRepo.addInspiration(
        '第二条',
        createdAt: t.add(const Duration(minutes: 1)),
      );

      // 编辑排在下面的"第二条" → 应跳到魔毯顶部，方便马上处理
      await inspirationRepo.updateContent(second.id, '改过的第二条');

      final pool = await inspirationRepo.watchPool().first;
      expect(pool.map((e) => e.content).toList(), ['改过的第二条', '第一条']);
      final edited = pool[0];
      expect(edited.updatedAt.isAfter(edited.createdAt), isTrue);
    });

    test('编辑挂在小节里的灵感：只改内容，不动卡堆顺序', () async {
      final sectionId = await createSectionChain();
      final a = await inspirationRepo.addInspiration('卡A');
      final b = await inspirationRepo.addInspiration('卡B');
      await inspirationRepo.assignToSection(a.id, sectionId);
      await inspirationRepo.assignToSection(b.id, sectionId);

      // 编辑卡堆第二张（A）：不应改变卡堆顺序
      await inspirationRepo.updateContent(a.id, '改过的卡A');

      final cards = await inspirationRepo.watchSectionCards(sectionId).first;
      expect(cards.map((e) => e.content).toList(), ['卡B', '改过的卡A']);
    });
  });
}
