import 'dart:convert';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/presentation/outline/outline_page.dart'
    show outlineProvider;
import 'fidelity_canopy.dart';
import 'fidelity_book_growth.dart';
import 'fidelity_twigs.dart';
import 'fidelity_open_trunk.dart';
import 'fidelity_live_outline.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart'
    show ReadingArtComparison;

enum _Source {
  detail('高清'),
  master('母稿'),
  layers('分层'),
  trunk('木干'),
  stem('精纹'),
  roots('根盘'),
  slim('窄框');

  const _Source(this.label);
  final String label;
}

void main() => runApp(const FidelityReviewApp());

/// 只用进程内复验数据，关闭后不保留任何书稿。
class FidelityReviewApp extends StatefulWidget {
  const FidelityReviewApp({super.key});
  @override
  State<FidelityReviewApp> createState() => _ReviewState();
}

class _ReviewState extends State<FidelityReviewApp> {
  static const root = 'tree_fidelity_candidate';
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  late final repo = NovelRepository(db);
  late final ready = load();
  late int novelId, emptyId;
  bool growing = false;
  Future<BookGrowth>? growth;
  IllustratedArtAsset? asset;
  FidelityOpenTrunk? trunk;
  ui.Image? master, support, reference;
  _Source source = _Source.detail;
  Future<void>? loadingTiles;

  void switchBook() {
    if (growing) {
      final old = growth!;
      growth = null;
      // 生长书只释放专用画页，书稿仍由仓库保管，母稿继续供阅读使用。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        old.then<void>((pages) => pages.dispose(), onError: (_, _) {});
      });
    } else {
      growth = BookGrowth.load(root, image, master!);
    }
    setState(() => growing = !growing);
  }

  Future<void> loadSource(_Source next) async {
    switch (next) {
      case _Source.master:
        reference = await composeReference();
      case _Source.trunk:
        trunk = await FidelityOpenTrunk.load(asset!, image);
      case _Source.stem:
        await trunk!.loadDetails(image);
      case _Source.roots:
        await trunk!.loadRoots(image);
      default:
        break;
    }
  }

  Future<void> nextSource(BuildContext context) async {
    if (loadingTiles != null) return;
    final next = _Source.values[(source.index + 1) % _Source.values.length];
    if (next == _Source.master ||
        next == _Source.trunk ||
        next == _Source.stem ||
        next == _Source.roots) {
      setState(() {
        loadingTiles = loadSource(next);
      });
      try {
        await loadingTiles;
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('${next.label}加载失败 $error')));
        }
        return;
      } finally {
        if (mounted) setState(() => loadingTiles = null);
      }
      if (!mounted) return;
    }
    // 旧画面仍可能在本帧绘制，下一帧切换后才释放对应的独立图页。
    if (source == _Source.master) {
      final old = reference!;
      reference = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    } else if (source == _Source.slim) {
      final old = trunk!;
      trunk = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    } else if (source == _Source.roots) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        trunk?.clearDetails();
      });
    }
    setState(() => source = next);
  }

  // 原稿和地影在原生画布合成，确保与分层模式使用相同的栅格化路径。
  Future<ui.Image> composeReference() async {
    final shadow = await image('ground-contact');
    final tree = master!;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawImage(shadow, const ui.Offset(0, 1278), ui.Paint())
      ..drawImage(tree, ui.Offset.zero, ui.Paint());
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(tree.width, tree.height);
    } finally {
      picture.dispose();
      shadow.dispose();
    }
  }

  Future<ui.Image> image(String name) async {
    final bytes = await rootBundle.load('$root/$name.png');
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<FidelityTwigs> load() async {
    final layout = jsonDecode(
      await rootBundle.loadString('$root/art_layout.json'),
    );
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    final cards = InspirationRepository(db);
    novelId = (await repo.createNovel(title: '魔树阅读复验'))!.id;
    emptyId = (await repo.createNovel(title: '生长书'))!.id;
    await db.transaction(() async {
      for (var i = 1; i <= 30; i++) {
        final chapter = await repo.createChapter(
          novelId: novelId,
          title: '第$i章',
        );
        for (var j = 1; j <= 3; j++) {
          final section = await repo.createSection(
            chapterId: chapter.id,
            title: '第$j节',
          );
          final card = await cards.addInspiration(
            '第$i章 · 第$j节\n\n点击卡片试写。复验数据仅在本次运行中保留。',
          );
          await cards.assignToSection(card.id, section.id);
        }
      }
    });
    asset = await IllustratedArtAsset.load(
      '$root/tree_soil.json',
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    await asset!.prepareReadingFrames();
    master = await image('master');
    final sheet = await image('plaque-support-sheet-v1');
    try {
      support = await FidelityTwigs.branchBark(master!, sheet);
    } finally {
      sheet.dispose();
    }
    final twigs = FidelityTwigs(tree, master!, supportSheet: support);
    try {
      await twigs.prepareSupports(lighting: asset!.usesWideChapters);
      return twigs;
    } catch (_) {
      twigs.disposeSupports();
      rethrow;
    }
  }

  Future<void> rename(BuildContext context, int id) async {
    final items = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(outlineProvider(growing ? emptyId : novelId)).requireValue;
    final title = items.firstWhere((c) => c.chapter.id == id).chapter.title;
    var draft = title;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名这一章'),
        content: TextFormField(
          initialValue: title,
          autofocus: true,
          onChanged: (v) => draft = v,
          onFieldSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, draft),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (mounted && result != null && result.trim().isNotEmpty) {
      await repo.renameChapter(id, result.trim());
    }
  }

  @override
  void dispose() {
    growth?.then<void>((pages) => pages.dispose(), onError: (_, _) {});
    ready
        .then<void>((twigs) => twigs.disposeSupports(), onError: (_, _) {})
        .whenComplete(() async {
          // 对照图解码和合成可能仍在引用母稿，等该次请求结束后统一释放。
          await loadingTiles?.catchError((_) {});
          trunk?.dispose();
          asset?.dispose();
          reference?.dispose();
          master?.dispose();
          support?.dispose();
          return db.close();
        });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [appDatabaseProvider.overrideWithValue(db)],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'LXGWWenKai'),
      home: Scaffold(
        backgroundColor: const Color(0xfff5ead0),
        body: SafeArea(
          child: FutureBuilder<FidelityTwigs>(
            future: ready,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('复验加载失败 ${snapshot.error}'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              Widget scene(BookGrowth? pages) => FidelityLiveOutline(
                key: ValueKey(growing),
                novelId: growing ? emptyId : novelId,
                asset: asset!,
                twigs: snapshot.requireData,
                growth: pages,
                onRenameChapter: (id) => rename(context, id),
              );
              final review = Stack(
                fit: StackFit.expand,
                children: [
                  if (asset!.usesWideChapters)
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: _Parchment(
                          asset!,
                          MediaQuery.devicePixelRatioOf(context),
                        ),
                      ),
                    ),
                  if (!growing)
                    ReadingArtComparison(
                      showDetail:
                          source == _Source.detail ||
                          source == _Source.stem ||
                          source == _Source.roots ||
                          source == _Source.trunk ||
                          source == _Source.slim,
                      supportStudy: source == _Source.slim,
                      matureCloseup: source == _Source.roots
                          ? trunk?.drawRoots
                          : source == _Source.stem
                          ? trunk?.drawDetails
                          : source == _Source.trunk || source == _Source.slim
                          ? trunk?.draw
                          : null,
                      master: source == _Source.master ? reference : null,
                      child: scene(null),
                    )
                  else
                    FutureBuilder<BookGrowth>(
                      future: growth,
                      builder: (_, state) {
                        if (state.hasError) {
                          return Center(child: Text('生长加载失败 ${state.error}'));
                        }
                        if (!state.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return scene(state.requireData);
                      },
                    ),
                  if (!growing && asset!.usesWideChapters)
                    Positioned(
                      top: 0,
                      left: 8,
                      child: TextButton(
                        onPressed: loadingTiles != null
                            ? null
                            : () => nextSource(context),
                        child: Text(
                          loadingTiles != null ? '载入中' : source.label,
                          style: const TextStyle(color: Color(0xff50351d)),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 0,
                    right: 8,
                    child: TextButton(
                      onPressed: switchBook,
                      child: Text(
                        growing ? '示例书' : '生长书',
                        style: const TextStyle(color: Color(0xff50351d)),
                      ),
                    ),
                  ),
                ],
              );
              if (!asset!.usesWideChapters) return review;
              return TextButtonTheme(
                data: TextButtonThemeData(
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xff50351d),
                    backgroundColor: const Color(0xf5fff2d9),
                    side: const BorderSide(color: Color(0x88794e21)),
                  ),
                ),
                child: review,
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Parchment extends CustomPainter {
  _Parchment(this.asset, this.dpr);
  final IllustratedArtAsset asset;
  final double dpr;
  @override
  void paint(Canvas canvas, Size size) =>
      asset.drawParchment(canvas, size, dpr);
  @override
  bool shouldRepaint(_Parchment old) => old.asset != asset || old.dpr != dpr;
  @override
  bool? hitTest(Offset position) => false;
}
