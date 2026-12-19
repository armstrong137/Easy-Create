import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// 应用唯一数据库（纯本地 SQLite，无账号无后端）
@DriftDatabase(tables: [Novels, Chapters, Sections, Inspirations])
class AppDatabase extends _$AppDatabase {
  /// 原生端使用本地文件。Web 在展示写作入口前先确认浏览器能持久保存。
  AppDatabase() : super(driftDatabase(name: _name));
  AppDatabase._web(super.executor);
  static const _name = 'novel_app';

  /// 测试用：允许注入内存数据库等任意执行器
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v2：灵感新增 chapter_id（可直接挂靠到章下）
      if (from < 2) {
        await m.addColumn(inspirations, inspirations.chapterId);
      }
    },
    beforeOpen: (details) async {
      // 开启外键约束：级联删除（删小说→删章→删节）与
      // 删节/删章时灵感放回魔毯（section_id / chapter_id 置 NULL）都依赖它
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  static Future<AppDatabase> openWeb() async {
    var persistent = false;
    final db = AppDatabase._web(
      driftDatabase(
        name: _name,
        web: DriftWebOptions(
          sqlite3Wasm: Uri.parse('sqlite3.wasm'),
          driftWorker: Uri.parse('drift_worker.js'),
          onResult: (result) {
            persistent =
                result.chosenImplementation !=
                WasmStorageImplementation.inMemory;
          },
        ),
      ),
    );
    try {
      // 触发数据库实际打开和迁移。临时内存库也能读写，不能仅凭查询成功放行。
      await db.customSelect('SELECT 1').getSingle();
      if (!persistent) throw StateError('浏览器未提供可持久保存的书库');
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }
}
