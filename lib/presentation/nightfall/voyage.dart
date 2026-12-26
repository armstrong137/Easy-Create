import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'palette.dart';
import 'jacket.dart';
import '../../core/content_font.dart';
import '../../core/planet_constants.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../home/home_page.dart' show novelsProvider, inspirationPoolProvider;
import '../outline/manuscript.dart';
import '../outline/outline_page.dart'
    show
        chapterInspirationsProvider,
        sectionInspirationsProvider,
        outlineProvider;
import '../shared/quick_capture/capture_button_prefs.dart';
import 'bottles.dart';
import 'chart.dart';
import 'cinema.dart';
import 'cut.dart';
import 'deck.dart';
import 'ink.dart';
import 'reel.dart';
import 'return_to_night.dart';

class NightApp extends StatefulWidget {
  const NightApp({super.key, required this.classic});
  final Widget classic;
  @override
  State<NightApp> createState() => _NightAppState();
}

class _NightAppState extends State<NightApp> {
  bool classic = false;
  @override
  Widget build(BuildContext context) {
    if (classic) {
      return ReturnToNight(
        leave: () => setState(() => classic = false),
        child: widget.classic,
      );
    }
    return MaterialApp(
      title: 'Easy Create',
      debugShowCheckedModeBanner: false,
      theme: const Folio(false).theme,
      darkTheme: const Folio(true).theme,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Folio.of(context).dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: child!,
      ),
      home: _Voyage(leave: () => setState(() => classic = true)),
    );
  }
}

class _Voyage extends ConsumerStatefulWidget {
  const _Voyage({required this.leave});
  final VoidCallback leave;
  @override
  ConsumerState<_Voyage> createState() => _VoyageState();
}

// 只有大纲或内容变动才重新整理全书，翻幕只更新位置。
final _shotsProvider = Provider.autoDispose.family<List<Shot>, int>(
  (ref, id) => storyShots(
    ref.watch(outlineProvider(id)).requireValue,
    ref.watch(chapterInspirationsProvider(id)).requireValue,
    ref.watch(sectionInspirationsProvider(id)).requireValue,
  ),
);

class _VoyageState extends ConsumerState<_Voyage> {
  late final prefs = ref.read(sharedPreferencesProvider);
  late int? bookId = prefs.getInt('night.book');
  int sample = 0;
  int sceneOf(int id) =>
      (prefs.getInt('night.scene.$id') ?? id - 1) % scenes.length;
  String anchor(int id) => 'night.anchor.$id';

  void choose(int id) => setState(() {
    bookId = id;
    prefs.setInt('night.book', id);
  });
  void mark(int id, (int, int) location, [int? card]) {
    setState(() {
      prefs.setStringList(anchor(id), [
        '${location.$1}',
        '${location.$2}',
        '${card ?? 0}',
      ]);
    });
  }

  void notice(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  Future<T?> push<T>(Widget page) => Navigator.of(
    context,
  ).push<T>(CupertinoPageRoute<T>(builder: (_) => page));
  Future<String?> sheet(List<Widget> items) => showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * .72,
      ),
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(9, 0, 9, 20),
          children: items,
        ),
      ),
    ),
  );
  Widget choice(
    String key,
    IconData icon,
    String text, {
    String? detail,
    Widget? leading,
    bool selected = false,
  }) => Builder(
    builder: (ctx) => ListTile(
      selected: selected,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: leading ?? Icon(icon, color: Folio.of(ctx).ink),
      trailing: Icon(
        selected ? CupertinoIcons.checkmark_alt : CupertinoIcons.chevron_right,
        size: 16,
        color: selected ? Folio.of(ctx).tint : Folio.of(ctx).secondary,
      ),
      title: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
      ),
      subtitle: detail == null ? null : Text(detail),
      onTap: () => Navigator.pop(ctx, key),
    ),
  );
  Future<void> library(List<Novel> books, Novel? book) async {
    final selected = await sheet([
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 0, 10),
        child: Text(
          '我的书库',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
      ),
      choice('add', CupertinoIcons.add_circled, '新建作品'),
      for (final b in books)
        choice(
          '${b.id}',
          CupertinoIcons.book,
          b.title,
          leading: SizedBox(
            width: 35,
            child: Jacket(title: b.title, scene: sceneOf(b.id), small: true),
          ),
          selected: book == b,
        ),
      Divider(color: Folio.of(context).line, height: 22),
      choice('demo', CupertinoIcons.sparkles, '借一个开场', detail: '鲸背之城、借光的人、第零站'),
      choice('legacy', CupertinoIcons.globe, '切回星卷', detail: '从星卷的设置返回书库'),
    ]);
    if (!mounted || selected == null) return;
    switch (selected) {
      case 'add':
        await start();
      case 'legacy':
        widget.leave();
      case 'demo':
        choose(0);
      default:
        choose(int.parse(selected));
    }
  }

  Future<void> start({
    int? through,
    Novel? rename,
    bool coverOnly = false,
  }) async {
    final seed = through == null ? null : openings[sample];
    final result = await showModalBottomSheet<(String, int)>(
      isScrollControlled: true,
      useSafeArea: true,
      context: context,
      builder: (_) => _NameSheet(
        initial: rename?.title ?? seed?.title.replaceAll(' ', '') ?? '',
        rename: rename != null,
        coverOnly: coverOnly,
        scene: rename == null ? sample : sceneOf(rename.id),
        passage: seed?.lines.take(through ?? 0).join(''),
      ),
    );
    if (result == null || !mounted) return;
    final (value, scene) = result;
    if (coverOnly) {
      await prefs.setInt('night.scene.${rename!.id}', scene);
      if (mounted) setState(() {});
      return;
    }
    final repo = ref.read(novelRepositoryProvider);
    if (rename != null) {
      try {
        await repo.renameNovel(rename.id, value, expectedTitle: rename.title);
      } catch (_) {
        if (mounted) notice('书名已更改或无法保存，请重试');
      }
      return;
    }
    final db = ref.read(appDatabaseProvider);
    final notes = ref.read(inspirationRepositoryProvider);
    try {
      final result = await db.transaction(() async {
        final book = await repo.createNovel(title: value);
        if (book == null) return null;
        final chapter = await repo.createChapter(novelId: book.id);
        final prefix = <Inspiration>[];
        if (seed != null) {
          for (final text in seed.lines.take(through!)) {
            final note = await notes.addInspiration(text);
            await notes.assignToChapter(note.id, chapter.id);
            prefix.add(note.copyWith(cardOrder: prefix.length));
          }
        }
        return (book, chapter, prefix);
      });
      if (!mounted) return;
      if (result == null) {
        notice('书库已满，最多可保存 $kMaxNovels 部作品');
        return;
      }
      final (book, chapter, prefix) = result;
      prefs.setInt('night.scene.${book.id}', scene);
      choose(book.id);
      await edit(book, Stop(chapter, null, prefix));
    } catch (_) {
      if (mounted) notice('新书未能打开，请检查书库');
    }
  }

  Future<void> edit(Novel book, Stop stop, [Inspiration? card]) async {
    final id = await push<int>(
      NightInk(
        title: stop.title,
        backdrop: sceneOf(book.id),
        previous: card == null
            ? stop.cards.lastOrNull?.content.characters.takeLast(36).join()
            : null,
        chapterId: stop.chapter.id,
        sectionId: stop.section?.id,
        card: card,
      ),
    );
    if (mounted && id != null) mark(book.id, stop.location, id);
  }

  Future<void> bottles(bool quick, [Novel? book, Stop? stop]) async {
    final id = await push<int>(
      NightBottles(
        capture: quick,
        destination: stop?.title,
        chapterId: stop?.chapter.id,
        sectionId: stop?.section?.id,
      ),
    );
    if (mounted && id != null && book != null && stop != null) {
      mark(book.id, stop.location, id);
    }
  }

  Future<void> demoFilm() async {
    final id = await push<int>(
      NightCinema(
        title: openings[sample].title,
        cards: sampleCards(sample),
        headings: const {},
        backdrop: sample,
        demo: true,
      ),
    );
    if (mounted && id != null) await start(through: id);
  }

  Future<void> chart(Novel book, Stop? stop, {bool read = false}) async {
    final target = await push<(int, int)>(
      read
          ? Manuscript(
              folio: true,
              editCard: (card) async {
                final shot = ref
                    .read(_shotsProvider(book.id))
                    .where((s) => s.card?.id == card.id)
                    .firstOrNull;
                if (shot != null) await edit(book, shot.stop, card);
              },
              title: book.title,
              novelId: book.id,
              current: stop?.location,
            )
          : NightChart(
              book: book,
              chapterId: stop?.chapter.id,
              sectionId: stop?.section?.id,
            ),
    );
    if (mounted && target != null) mark(book.id, target);
  }

  Future<void> play(
    Novel book,
    List<Shot> shots,
    Shot? shot, {
    bool cut = false,
  }) async {
    final cards = [for (final s in shots) ?s.card];
    if (cards.isEmpty) {
      notice('先写下一段文字，就可以放映了');
      return;
    }
    final id = await push<int>(
      cut
          ? NightCut(
              title: shot!.stop.title,
              cards: shot.stop.cards,
              backdrop: sceneOf(book.id),
            )
          : NightCinema(
              title: book.title,
              cards: cards,
              headings: {
                for (final s in shots)
                  if (s.card case final c?) c.id: s.stop.title,
              },

              backdrop: sceneOf(book.id),
            ),
    );
    if (!mounted || id == null) return;
    final source = shots.firstWhere((s) => s.card?.id == id);
    mark(book.id, source.stop.location, id);
    await edit(book, source.stop, source.card);
  }

  Future<void> actions(Novel book, List<Shot> shots, Shot? current) async {
    final which = await sheet([
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Text(
          book.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
        ),
      ),
      if (current?.card != null)
        choice('edit', CupertinoIcons.pencil, '编辑当前段落'),
      if (current?.card != null) choice('cut', CupertinoIcons.film, '剪辑分镜'),
      choice('read', CupertinoIcons.book, '通读、检索与复制全书'),
      choice(
        'scene',
        CupertinoIcons.photo,
        '更换封面',
        leading: SizedBox(
          width: 35,
          child: Jacket(
            title: book.title,
            scene: sceneOf(book.id),
            small: true,
          ),
        ),
      ),
      choice('rename', CupertinoIcons.textformat, '修改书名'),
    ]);
    if (!mounted) return;
    switch (which) {
      case 'edit':
        await edit(book, current!.stop, current.card);
      case 'cut':
        await play(book, shots, current, cut: true);
      case 'read':
        await chart(book, current?.stop, read: true);
      case 'rename':
        await start(rename: book);
      case 'scene':
        await start(rename: book, coverOnly: true);
    }
  }

  Widget progress({VoidCallback? retry}) => Scaffold(
    body: Center(
      child: retry == null
          ? const CupertinoActivityIndicator()
          : TextButton(onPressed: retry, child: const Text('书稿暂时未能打开，轻点重试')),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(novelsProvider);
    final ideas = ref.watch(inspirationPoolProvider).value?.length ?? 0;
    if (libraryState.hasError) {
      return progress(retry: () => ref.invalidate(novelsProvider));
    }
    if (!libraryState.hasValue) return progress();
    final books = libraryState.requireValue;
    final book = bookId == 0
        ? null
        : books.where((b) => b.id == bookId).firstOrNull ?? books.firstOrNull;
    if (book == null) {
      return Deck(
        demo: true,
        covers: [
          for (int i = 0; i < openings.length; i++)
            (title: openings[i].title, scene: i),
        ],
        selected: sample,
        select: (i) => setState(() => sample = i),
        index: sample,
        total: openings.length,
        ideas: ideas,
        library: () => library(books, null),
        addBook: start,
        chart: start,
        actions: demoFilm,
        move: (delta) =>
            setState(() => sample = (sample + delta) % openings.length),
        open: demoFilm,
        write: () => start(through: 1),
        play: demoFilm,
        bottles: bottles,
      );
    }
    final id = book.id;
    final outline = ref.watch(outlineProvider(id));
    final chapters = ref.watch(chapterInspirationsProvider(id));
    final sections = ref.watch(sectionInspirationsProvider(id));
    if (outline.hasError || chapters.hasError || sections.hasError) {
      return progress(
        retry: () {
          ref.invalidate(outlineProvider(id));
          ref.invalidate(chapterInspirationsProvider(id));
          ref.invalidate(sectionInspirationsProvider(id));
        },
      );
    }
    final waiting =
        !outline.hasValue || !chapters.hasValue || !sections.hasValue;
    final shots = waiting ? const <Shot>[] : ref.watch(_shotsProvider(id));
    final last = prefs.getStringList(anchor(id))?.map(int.tryParse).toList();
    var index = -1;
    if (last != null && last.length == 3) {
      index = shots.indexWhere((s) => s.card?.id == last[2]);
      if (index < 0) {
        index = shots.indexWhere((s) => s.stop.location == (last[0], last[1]));
      }
    }
    if (index < 0) index = 0;
    final current = shots.isEmpty ? null : shots[index];
    Future<void> write([Inspiration? card]) async {
      if (waiting) return;
      if (current != null) {
        await edit(book, current.stop, card);
        return;
      }
      try {
        final chapter = await ref
            .read(novelRepositoryProvider)
            .createChapter(novelId: id);
        if (mounted) await edit(book, Stop(chapter, null, null));
      } catch (_) {
        if (mounted) notice('暂时无法打开引子，请重试');
      }
    }

    return Deck(
      covers: [for (final b in books) (title: b.title, scene: sceneOf(b.id))],
      selected: books.indexOf(book),
      select: (i) => choose(books[i].id),
      waiting: waiting,
      index: index,
      total: shots.isEmpty ? 1 : shots.length,
      ideas: ideas,
      shot: current,
      library: () => library(books, book),
      addBook: start,
      chart: () => chart(book, current?.stop),
      actions: () => actions(book, shots, current),
      move: (delta) {
        final next = index + delta;
        if (next < 0 || next >= shots.length) return;
        HapticFeedback.selectionClick();
        mark(id, shots[next].stop.location, shots[next].card?.id);
      },
      open: () => write(current?.card),
      write: write,
      play: () => play(book, shots, current),
      bottles: (quick) => bottles(quick, book, current?.stop),
    );
  }
}

class _NameSheet extends StatefulWidget {
  const _NameSheet({
    required this.initial,
    required this.rename,
    required this.scene,
    required this.coverOnly,
    this.passage,
  });
  final bool rename, coverOnly;
  final String initial;
  final int scene;
  final String? passage;
  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final name = TextEditingController(text: widget.initial);
  late int scene = widget.scene;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void done() {
    final value = name.text.trim();
    if (value.isNotEmpty) Navigator.pop(context, (value, scene));
  }

  @override
  Widget build(BuildContext context) {
    final p = Folio.of(context);
    final screen = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final h = (screen.height - keyboard) * .27;
    final size = h
        .clamp(84.0, (screen.width - 86) / 3 / .672)
        .clamp(84.0, 174.0);
    final title = widget.coverOnly
        ? '更换封面'
        : widget.rename
        ? '修改书名'
        : '新建作品';
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(19, 0, 19, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: p.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 23,
                      ),
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.pop(context),
                    child: Icon(
                      CupertinoIcons.clear_circled_solid,
                      color: p.secondary,
                      size: 27,
                    ),
                  ),
                ],
              ),
              if (!widget.coverOnly) ...[
                const SizedBox(height: 12),
                TextField(
                  autofocus: true,
                  controller: name,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => done(),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none,
                    ),
                    hintText: '书名',
                    filled: true,
                    fillColor: p.wash,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 13,
                    ),
                  ),
                  style: TextStyle(fontSize: 18, color: p.ink),
                ),
              ],
              if (!widget.rename || widget.coverOnly)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 21),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (int i = 0; i < scenes.length; i++)
                        Semantics(
                          button: true,
                          label: const ['海潮', '松林', '落日'][i],
                          selected: scene == i,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (scene == i) return;
                              HapticFeedback.selectionClick();
                              setState(() => scene = i);
                            },
                            child: AnimatedContainer(
                              duration: Duration(
                                milliseconds:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? 0
                                    : 160,
                              ),
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: scene == i
                                      ? p.tint
                                      : Colors.transparent,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: SizedBox(
                                height: size,
                                child: Jacket(
                                  title: name.text.trim(),
                                  scene: i,
                                  small: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                const SizedBox(height: 20),
              if (widget.passage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    widget.passage!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: contentTextStyle(
                      text: widget.passage!,
                      color: p.secondary,
                      fontSize: 15,
                      height: 1.5,
                    ),
                  ),
                ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(vertical: 13),
                color: p.tint,
                borderRadius: BorderRadius.circular(100),
                disabledColor: p.wash,
                onPressed: name.text.trim().isEmpty ? null : done,
                child: Text(
                  widget.rename
                      ? '保存'
                      : widget.passage != null
                      ? '接着写'
                      : '写下第一句',
                  style: TextStyle(
                    color: name.text.trim().isEmpty
                        ? p.secondary
                        : Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
