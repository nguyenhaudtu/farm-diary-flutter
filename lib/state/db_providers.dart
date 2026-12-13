import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm, leftOuterJoin;

import '../core/format/vn_format.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo/demo_seeder.dart';
import '../data/local/app_database.dart';
import '../data/repositories/garden_repository.dart';
import '../data/repositories/image_repository.dart';
import '../domain/services/tree_rules.dart';
import '../data/repositories/money_repository.dart';
import '../data/repositories/recipe_repository.dart';
import '../data/repositories/guide_repository.dart';
import '../domain/services/guide_rules.dart' show GuideEntry;
import 'data_providers.dart' show shiftsStreamProvider;
import '../data/repositories/settings_repository.dart';
import '../data/repositories/shift_repository.dart';
import '../data/repositories/stock_repository.dart';
import '../data/repositories/undo_repository.dart';
import '../core/i18n/i18n.dart';

/// CSDL cục bộ. Test override bằng `AppDatabase(NativeDatabase.memory())`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});

final undoRepositoryProvider =
    Provider((ref) => UndoRepository(ref.watch(appDatabaseProvider)));

final stockRepositoryProvider = Provider((ref) => StockRepository(
    ref.watch(appDatabaseProvider), ref.watch(undoRepositoryProvider)));

final shiftRepositoryProvider = Provider((ref) => ShiftRepository(
      ref.watch(appDatabaseProvider),
      ref.watch(undoRepositoryProvider),
      ref.watch(stockRepositoryProvider),
    ));

final moneyRepositoryProvider = Provider((ref) => MoneyRepository(
    ref.watch(appDatabaseProvider), ref.watch(undoRepositoryProvider)));

final gardenRepositoryProvider = Provider((ref) => GardenRepository(
    ref.watch(appDatabaseProvider), ref.watch(undoRepositoryProvider)));

/// Cây theo năm trồng của từng lô.
final treeGroupsStreamProvider = StreamProvider<List<PlotTreeGroupRow>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.plotTreeGroups)
        ..where((g) => g.deleted.equals(false))
        ..orderBy([(g) => OrderingTerm.asc(g.plantedYear)]))
      .watch();
});

/// Chu kỳ ra hoa (mới nhất trước).
final cyclesStreamProvider = StreamProvider<List<CycleRow>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.cycles)
        ..where((c) => c.deleted.equals(false))
        ..orderBy([(c) => OrderingTerm.desc(c.bloomStartDate)]))
      .watch();
});

/// Tuổi tối thiểu (năm) để tính là cây kinh doanh.
final matureAgeProvider = StreamProvider<int>((ref) => ref
    .watch(settingsRepositoryProvider)
    .watch<num>(GardenRepository.kMatureAge)
    .map((v) => v?.toInt() ?? TreeRules.defaultMatureAge));

/// Số cây kinh doanh / cây tơ của cả vườn (lô có khai báo theo năm trồng thì
/// chia theo tuổi; lô chưa khai báo coi toàn bộ là cây kinh doanh).
final treeCountsProvider = Provider<TreeCounts>((ref) {
  final plots = ref.watch(plotsStreamProvider).value ?? const [];
  final groups = ref.watch(treeGroupsStreamProvider).value ?? const [];
  final age = ref.watch(matureAgeProvider).value ?? TreeRules.defaultMatureAge;
  final now = DateTime.now();
  var mature = 0;
  var young = 0;
  for (final p in plots) {
    final c = TreeRules.forPlot(
      plotTotal: p.treeCount,
      groups: [
        for (final g in groups)
          if (g.plotId == p.id) TreeGroupInfo(g.plantedYear, g.treeCount),
      ],
      now: now,
      matureAge: age,
    );
    mature += c.mature;
    young += c.young;
  }
  return TreeCounts(mature, young);
});

/// Tổng số cây kinh doanh của vườn (mẫu số chi phí bình quân / cây).
final totalTreesProvider =
    Provider<AsyncValue<int>>((ref) {
  final plots = ref.watch(plotsStreamProvider);
  if (plots.isLoading) return const AsyncLoading();
  return AsyncData(ref.watch(treeCountsProvider).mature);
});

final guideRepositoryProvider = Provider((ref) => GuideRepository(
    ref.watch(appDatabaseProvider), ref.watch(undoRepositoryProvider)));

final guideStreamProvider = StreamProvider<List<GuideEntry>>(
    (ref) => ref.watch(guideRepositoryProvider).watchAll());

final recipeRepositoryProvider =Provider((ref) => RecipeRepository(
    ref.watch(appDatabaseProvider), ref.watch(undoRepositoryProvider)));

final recipesStreamProvider = StreamProvider<List<RecipeRow>>(
    (ref) => ref.watch(recipeRepositoryProvider).watchAll());

/// Tổ hợp phân thuốc lặp lại ≥ 2 ca mà chưa có công thức. Tính lại khi
/// công thức hoặc ca làm đổi.
final recipeSuggestionsProvider =
    FutureProvider.autoDispose<List<RecipeSuggestion>>((ref) {
  ref.watch(recipesStreamProvider);
  ref.watch(shiftsStreamProvider);
  return ref.watch(recipeRepositoryProvider).suggestions();
});

/// Một ca đầy đủ trường (ghi chú, giai đoạn, ảnh, ca mẫu…) cho chi tiết / form.
final shiftRowProvider = StreamProvider.autoDispose.family<ShiftRow?, String>(
    (ref, id) => ref.watch(shiftRepositoryProvider).watchRow(id));

/// Ca mẫu đã lưu.
final shiftTemplatesProvider = StreamProvider.autoDispose<List<ShiftRow>>(
    (ref) => ref.watch(shiftRepositoryProvider).watchTemplates());

/// Người làm đã dùng kèm giá / kiểu công gần nhất. Tính lại khi ca đổi.
final workerRatesProvider = FutureProvider.autoDispose<List<WorkerRate>>((ref) {
  ref.watch(shiftsStreamProvider);
  return ref.watch(shiftRepositoryProvider).workerRates();
});

/// Các lô (khu vực) đang dùng.
final plotsStreamProvider = StreamProvider<List<PlotRow>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.plots)..where((p) => p.deleted.equals(false)))
      .watch();
});

/// Chu kỳ ra hoa kèm tên lô (chọn ở form đợt thu hoạch).
class CycleOption {
  const CycleOption(this.id, this._label);
  final String id;
  final String _label;
  String get label => _label.tr;
}

final cycleOptionsProvider = StreamProvider<List<CycleOption>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final q = db.select(db.cycles).join([
    leftOuterJoin(db.plots, db.plots.id.equalsExp(db.cycles.plotId)),
  ])
    ..where(db.cycles.deleted.equals(false))
    ..orderBy([OrderingTerm.desc(db.cycles.bloomStartDate)]);
  return q.watch().map((rows) => [
        for (final r in rows)
          CycleOption(
            r.readTable(db.cycles).id,
            [
              r.readTableOrNull(db.plots)?.name ?? 'Chu kỳ'.tr,
              if (r.readTable(db.cycles).bloomStartDate != null)
                'ra hoa ${VnFormat.dayMonth(r.readTable(db.cycles).bloomStartDate!)}',
            ].join(' · '),
          ),
      ]);
});

/// Các vụ (mới nhất trước) — khoảng "Vụ" ở Nhật ký.
final seasonsStreamProvider = StreamProvider<List<SeasonRow>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.seasons)
        ..where((s) => s.deleted.equals(false))
        ..orderBy([(s) => OrderingTerm.desc(s.startDate)]))
      .watch();
});

/// Ngày đang chọn trên lịch Nhật ký (form Thêm ca lấy làm ngày mặc định).
class DiaryDayNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void select(DateTime? day) => state = day;
}

final diarySelectedDayProvider =
    NotifierProvider<DiaryDayNotifier, DateTime?>(DiaryDayNotifier.new);

final imageRepositoryProvider =
    Provider((ref) => ImageRepository(ref.watch(appDatabaseProvider)));

/// Ảnh nhỏ / ảnh lớn theo id (`image_blobs`), giữ trong bộ nhớ khi đang xem.
final imageThumbProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>(
        (ref, id) => ref.watch(imageRepositoryProvider).thumb(id));
final imageFullProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>(
        (ref, id) => ref.watch(imageRepositoryProvider).full(id));

/// Một hàng mặt hàng (đủ trường cho chi tiết / form Sửa / ảnh).
final itemRowProvider = StreamProvider.autoDispose.family<ItemRow?, String>(
    (ref, id) => ref.watch(stockRepositoryProvider).watchItem(id));

final settingsRepositoryProvider =
    Provider((ref) => SettingsRepository(ref.watch(appDatabaseProvider)));

final undoStackProvider = StreamProvider<UndoStackState>(
    (ref) => ref.watch(undoRepositoryProvider).watchState());

final undoHistoryProvider = StreamProvider<List<UndoStepRow>>(
    (ref) => ref.watch(undoRepositoryProvider).watchHistory());

final demoSeederProvider = Provider((ref) => DemoSeeder(
      db: ref.watch(appDatabaseProvider),
      undo: ref.watch(undoRepositoryProvider),
      stock: ref.watch(stockRepositoryProvider),
      shifts: ref.watch(shiftRepositoryProvider),
      settings: ref.watch(settingsRepositoryProvider),
    ));
