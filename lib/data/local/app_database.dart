import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/models/farm_enums.dart';
import '../../domain/models/shift.dart' show ShiftStatus;
import '../../domain/models/stock_item.dart' show StockKind;
import 'converters.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    // 17 bảng đồng bộ (Code12.gs)
    Settings,
    Plots,
    Seasons,
    Cycles,
    Items,
    StockMoves,
    Shifts,
    ShiftItems,
    Labor,
    Reminders,
    WeatherDaily,
    HarvestBatches,
    HarvestGrades,
    StageGuides,
    Recipes,
    Payments,
    Expenses,
    // cục bộ
    PlotTreeGroups,
    ImageBlobs,
    Outbox,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Mở CSDL trên máy (Android/desktop: file SQLite; Web: WASM + OPFS/IndexedDB).
  factory AppDatabase.open() => AppDatabase(
        driftDatabase(
          name: 'farm_diary',
          // Tác vụ nền đang ghi thì chờ, không báo lỗi khóa ngay.
          native: DriftNativeOptions(
            setup: (db) => db.execute('PRAGMA busy_timeout = 5000'),
          ),
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  /// v2: chuyển schema về 17 bảng của Code12.gs (chưa phát hành bản nào
  /// dùng v1 → tạo lại toàn bộ).
  /// v3: thêm bảng cục bộ `image_blobs` (ảnh mặt hàng / ca đã nén).
  /// v4: bỏ 2 bảng Hoàn tác; lô thêm sơ đồ hàng.
  @override
  int get schemaVersion => 4;

  /// Gọi trước mọi lần người dùng ghi dữ liệu; ném [OldAppWriteException] khi
  /// app là bản cũ. Đồng bộ và khóa cục bộ `ui.*` / `sys.*` không đi qua đây.
  void Function()? writeGuard;

  /// Tên SQL của 17 bảng đồng bộ (đúng tên bảng trên Sheets).
  static const syncedTables = {
    'settings',
    'plots',
    'seasons',
    'cycles',
    'items',
    'stock_moves',
    'shifts',
    'shift_items',
    'labor',
    'reminders',
    'weather_daily',
    'harvest_batches',
    'harvest_grades',
    'stage_guides',
    'recipes',
    'payments',
    'expenses',
  };

  @override
  MigrationStrategy get migration => MigrationStrategy(
        // App và tác vụ nền có thể cùng mở CSDL lần đầu: tạo trọn trong một
        // giao dịch; chỉ mục còn sót từ lần tạo dở thì bỏ để tạo lại.
        onCreate: (m) => transaction(() async {
          final left = await customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              'AND sql IS NOT NULL').get();
          for (final r in left) {
            await customStatement(
                'DROP INDEX IF EXISTS "${r.read<String>('name')}"');
          }
          await m.createAll();
        }),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Bản thử nghiệm v1 (chưa phát hành): bỏ bảng cũ, tạo lại.
            for (final t in const [
              'plot_tree_groups', 'flower_cycles', 'seasons', 'harvests',
              'stock_items', 'stock_moves', 'shifts', 'shift_materials',
              'shift_labor', 'photos', 'recipes', 'recipe_items', 'expenses',
              'payments', 'guide_entries', 'settings', 'undo_steps',
              'undo_entries', 'plots',
            ]) {
              await customStatement('DROP TABLE IF EXISTS "$t"');
            }
            await m.createAll();
            return;
          }
          if (from < 3) await m.createTable(imageBlobs);
          if (from < 4) {
            // 2.22.0: bỏ Hoàn tác / Làm lại.
            await customStatement('DROP TABLE IF EXISTS "undo_entries"');
            await customStatement('DROP TABLE IF EXISTS "undo_steps"');
            // Lô: sơ đồ hàng cây (đồng bộ lên Sheet).
            await m.addColumn(plots, plots.treeRows);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA journal_mode = WAL');
        },
      );
}

/// App là bản cũ nên không được ghi (xem [AppDatabase.writeGuard]).
class OldAppWriteException implements Exception {
  const OldAppWriteException(this.message);

  final String message;

  @override
  String toString() => message;
}
