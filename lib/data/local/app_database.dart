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
    UndoSteps,
    UndoEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Mở CSDL trên máy (Android/desktop: file SQLite; Web: WASM + OPFS/IndexedDB).
  factory AppDatabase.open() => AppDatabase(
        driftDatabase(
          name: 'farm_diary',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  /// v2: chuyển schema về 17 bảng của Code12.gs (chưa phát hành bản nào
  /// dùng v1 → tạo lại toàn bộ).
  /// v3: thêm bảng cục bộ `image_blobs` (ảnh mặt hàng / ca đã nén).
  @override
  int get schemaVersion => 3;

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

  /// Bảng không tham gia Hoàn tác/Làm lại.
  static const nonUndoableTables = {
    'undo_steps',
    'undo_entries',
    'settings',
    'outbox',
    'image_blobs',
  };

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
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
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA journal_mode = WAL');
        },
      );
}
