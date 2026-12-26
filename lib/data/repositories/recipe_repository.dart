import 'package:drift/drift.dart';

import '../../domain/services/mix_order.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/services/recipe_suggest.dart';
export '../../domain/services/recipe_suggest.dart' show RecipeSuggestion;
import '../local/app_database.dart';
import '../local/id_gen.dart';
import 'db_writes.dart';

/// Một dòng công thức: mặt hàng + liều, theo THỨ TỰ PHA (vị trí trong danh sách).
class RecipeLine {
  const RecipeLine({required this.itemId, required this.qty});

  final String itemId;
  final double qty;

  factory RecipeLine.fromJson(Object? j) {
    final m = j is Map ? j : const {};
    final q = m['qty'];
    return RecipeLine(
      itemId: '${m['itemId'] ?? ''}',
      qty: q is num ? q.toDouble() : double.tryParse('$q') ?? 0,
    );
  }

  Map<String, Object?> toJson() => {'itemId': itemId, 'qty': qty};

  static List<RecipeLine> listFrom(List<Object?> raw) => [
        for (final l in raw)
          if (RecipeLine.fromJson(l).itemId.isNotEmpty) RecipeLine.fromJson(l),
      ];
}

/// Nội dung sửa được của công thức (form Thêm/Sửa).
class RecipeFields {
  const RecipeFields({
    required this.name,
    required this.kind,
    this.stage,
    this.lines = const [],
    this.waterL,
    this.method,
    this.note,
  });

  final String name;
  final RecipeKind kind;
  final GrowthStage? stage;
  final List<RecipeLine> lines;
  final double? waterL;
  final String? method;
  final String? note;

  factory RecipeFields.fromRow(RecipeRow r) => RecipeFields(
        name: r.name,
        kind: r.kind,
        stage: r.stage,
        lines: RecipeLine.listFrom(r.lines),
        waterL: r.waterL,
        method: r.method,
        note: r.note,
      );
}

class RecipeRepository {
  RecipeRepository(this.db, this.writes, {String Function()? newId})
      : _newId = newId ?? IdGen.next;

  final AppDatabase db;
  final DbWrites writes;
  final String Function() _newId;

  // ================================================================ Đọc

  Stream<List<RecipeRow>> watchAll() => (db.select(db.recipes)
        ..where((r) => r.deleted.equals(false))
        ..orderBy([(r) => OrderingTerm.asc(r.name)]))
      .watch();

  Future<RecipeRow> recipe(String id) =>
      (db.select(db.recipes)..where((r) => r.id.equals(id))).getSingle();

  /// Tổ hợp phân thuốc lặp lại từ [minCount] ca trở lên mà chưa có công thức.
  Future<List<RecipeSuggestion>> suggestions({int minCount = 2}) async {
    final shifts = await (db.select(db.shifts)
          ..where((s) => s.deleted.equals(false))
          ..orderBy([(s) => OrderingTerm.desc(s.date)]))
        .get();
    final lines = await (db.select(db.shiftItems)
          ..where((m) => m.deleted.equals(false))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    final names = {
      for (final i in await db.select(db.items).get()) i.id: i.name,
    };
    final rowsOf = <String, List<ShiftItemRow>>{};
    final byShift = <String, List<ShiftMix>>{};
    for (final l in lines) {
      (rowsOf[l.shiftId] ??= []).add(l);
    }
    for (final s in shifts) {
      final rows = rowsOf[s.id];
      if (rows == null) continue;
      byShift[s.id] = [
        for (final l in MixOrder.sort(rows, s.mix, (m) => m.id))
          ShiftMix(itemId: l.itemId, qty: l.qty),
      ];
    }
    final recipes = await (db.select(db.recipes)
          ..where((r) => r.deleted.equals(false)))
        .get();
    return RecipeSuggest.find(
      shifts: [
        for (final s in shifts)
          if (byShift[s.id] != null)
            ShiftForSuggest(
              id: s.id,
              date: s.date,
              workTypes: s.workTypes,
              stage: s.stage,
              mix: byShift[s.id]!,
            ),
      ],
      existing: [
        for (final r in recipes)
          {for (final l in RecipeLine.listFrom(r.lines)) l.itemId},
      ],
      itemName: (id) => names[id] ?? 'Mặt hàng',
      minCount: minCount,
    );
  }

  /// Phân thuốc của một ca theo thứ tự pha (nguồn "Lưu thành công thức").
  Future<List<RecipeLine>> linesOfShift(String shiftId) async {
    final rows = await (db.select(db.shiftItems)
          ..where((m) => m.shiftId.equals(shiftId) & m.deleted.equals(false))
          ..orderBy([(m) => OrderingTerm.asc(m.createdAt)]))
        .get();
    final s = await (db.select(db.shifts)..where((x) => x.id.equals(shiftId)))
        .getSingleOrNull();
    return [
      for (final r in MixOrder.sort(rows, s?.mix, (m) => m.id))
        RecipeLine(itemId: r.itemId, qty: r.qty),
    ];
  }

  /// Công thức nháp từ một ca (nút "Lưu thành công thức" ở chi tiết ca).
  /// null nếu ca không có phân thuốc / vật tư.
  Future<RecipeFields?> draftFromShift(String shiftId) async {
    final s = await (db.select(db.shifts)..where((x) => x.id.equals(shiftId)))
        .getSingleOrNull();
    if (s == null) return null;
    final merged = <String, double>{};
    for (final l in await linesOfShift(shiftId)) {
      merged[l.itemId] = (merged[l.itemId] ?? 0) + l.qty;
    }
    if (merged.isEmpty) return null;
    return RecipeFields(
      name: s.title,
      kind: RecipeSuggest.kindOf(s.workTypes),
      stage: s.stage,
      lines: [
        for (final e in merged.entries) RecipeLine(itemId: e.key, qty: e.value),
      ],
    );
  }

  // ================================================================ Ghi

  Future<String> create(RecipeFields f) {
    final name = f.name.trim();
    return writes.run((w) async {
      final id = _newId();
      await w.upsert(
        db.recipes,
        id,
        RecipesCompanion.insert(
          id: id,
          name: name,
          kind: f.kind,
          stage: Value(f.stage),
          lines: Value([for (final l in f.lines) l.toJson()]),
          waterL: Value(f.waterL),
          method: Value(_blankToNull(f.method)),
          note: Value(_blankToNull(f.note)),
        ),
      );
      return id;
    });
  }

  Future<void> update(String id, RecipeFields f) async {
    await recipe(id);
    await writes.run((w) async {
      await w.patch(db.recipes, id, RecipesCompanion(
        name: Value(f.name.trim()),
        kind: Value(f.kind),
        stage: Value(f.stage),
        lines: Value([for (final l in f.lines) l.toJson()]),
        waterL: Value(f.waterL),
        method: Value(_blankToNull(f.method)),
        note: Value(_blankToNull(f.note)),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  /// Nhân bản công thức (tên + " (bản sao)").
  Future<String> duplicate(String id) async {
    final r = await recipe(id);
    return create(RecipeFields(
      name: '${r.name} (bản sao)',
      kind: r.kind,
      stage: r.stage,
      lines: RecipeLine.listFrom(r.lines),
      waterL: r.waterL,
      method: r.method,
      note: r.note,
    ));
  }

  /// Xóa mềm. Các ca đã dùng giữ nguyên `recipeId` (chỉ là tham chiếu cũ).
  Future<void> delete(String id) async {
    await recipe(id);
    await writes.run((w) async {
      await w.patch(db.recipes, id, RecipesCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now()),
      ));
    });
  }

  static String? _blankToNull(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
