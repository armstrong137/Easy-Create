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
import 'fidelity_twigs.dart';
import 'fidelity_live_outline.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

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
  late int novelId;
  IllustratedArtAsset? asset;
  ui.Image? master, support;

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
    );
    master = await image('master');
    support = await image('plaque-support-sheet-v1');
    return FidelityTwigs(tree, master!, supportSheet: support);
  }

  Future<void> rename(BuildContext context, int id) async {
    final items = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(outlineProvider(novelId)).requireValue;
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
    ready.then<void>((_) {}, onError: (_, _) {}).whenComplete(() {
      asset?.dispose();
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
              return FidelityLiveOutline(
                novelId: novelId,
                asset: asset!,
                twigs: snapshot.requireData,
                onRenameChapter: (id) => rename(context, id),
              );
            },
          ),
        ),
      ),
    ),
  );
}
