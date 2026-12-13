import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/app_database.dart';
import '../local/tables.dart';

/// Ghi xuống DB trong một bước Hoàn tác. Mọi thao tác ghi của repository
/// PHẢI đi qua writer này để chụp lại hàng trước/sau khi sửa.
class UndoWriter {
  UndoWriter._(this.db);

  final AppDatabase db;
  final Map<String, _Touched> _touched = {};

  Future<void> _capture(TableInfo<Table, Object?> table, String key) async {
    final k = '${table.actualTableName}|$key';
    if (_touched.containsKey(k)) return;
    _touched[k] = _Touched(
      table.actualTableName,
      key,
      await _readRaw(db, table, key),
    );
  }

  /// Thêm mới hoặc ghi đè cả hàng.
  Future<void> upsert<T extends HasId, D>(
    TableInfo<T, D> table,
    String id,
    Insertable<D> row,
  ) async {
    await _capture(table, id);
    await db.into(table).insertOnConflictUpdate(row);
    await _stamp(db, table, id);
  }

  /// Sửa một số cột.
  Future<void> patch<T extends HasId, D>(
    TableInfo<T, D> table,
    String id,
    Insertable<D> changes,
  ) async {
    await _capture(table, id);
    await (db.update(table)..where((t) => t.id.equals(id))).write(changes);
    await _stamp(db, table, id);
  }

  /// XÓA MỀM: `deleted = 1` (giữ hàng để đồng bộ việc xóa lên Sheets).
  /// Mọi truy vấn hiển thị / tính toán đều bỏ qua hàng đã xóa mềm.
  Future<void> delete<T extends HasId, D>(
    TableInfo<T, D> table,
    String id,
  ) async {
    await _capture(table, id);
    await db.customUpdate(
      'UPDATE "${table.actualTableName}" SET "deleted" = 1 WHERE "id" = ?',
      variables: [Variable<String>(id)],
      updates: {table},
      updateKind: UpdateKind.update,
    );
    await _stamp(db, table, id);
  }

  /// Như [delete] nhưng nhận bảng bất kỳ (xóa hàng loạt theo tên bảng).
  Future<void> deleteAny(TableInfo<Table, Object?> table, String id) async {
    await _capture(table, id);
    await db.customUpdate(
      'UPDATE "${table.actualTableName}" SET "deleted" = 1 WHERE "id" = ?',
      variables: [Variable<String>(id)],
      updates: {table},
      updateKind: UpdateKind.update,
    );
    await _stamp(db, table, id);
  }

  bool get hasChanges => _touched.isNotEmpty;
}

class _Touched {
  _Touched(this.table, this.key, this.before);
  final String table;
  final String key;
  final Map<String, Object?>? before;
}

/// Không hoàn tác / làm lại được vì dữ liệu đã đổi (máy khác sửa) hoặc bước
/// đã bị khóa.
class UndoBlockedException implements Exception {
  const UndoBlockedException.changed()
      : message = 'Không hoàn tác được: dữ liệu đã được sửa sau đó '
            '(có thể từ máy khác). Hãy sửa trực tiếp.';
  const UndoBlockedException.locked()
      : message = 'Không còn thao tác nào hoàn tác được.';
  final String message;

  @override
  String toString() => message;
}

class UndoStackState {
  const UndoStackState({this.undoLabel, this.redoLabel});
  final String? undoLabel;
  final String? redoLabel;
  bool get canUndo => undoLabel != null;
  bool get canRedo => redoLabel != null;
}

/// Hoàn tác / Làm lại theo TỪNG THAO TÁC LƯU (bản 178: mỗi lần lưu = 1 bước).
///
/// Mỗi bước lưu ảnh chụp thô (giá trị cột SQLite) của các hàng bị chạm,
/// trước và sau khi sửa. Hoàn tác = ghi lại "trước", Làm lại = ghi lại "sau".
/// Ghi bước mới sẽ xóa ngăn Làm lại.
class UndoRepository {
  UndoRepository(this.db, {this.maxSteps = 200});

  final AppDatabase db;
  final int maxSteps;

  static final Object _zoneKey = Object();

  /// Chạy [body] trong một giao dịch và ghi thành MỘT bước Hoàn tác.
  /// Gọi lồng nhau (repo gọi repo) thì gộp vào bước ngoài cùng — theo Zone,
  /// nên hai thao tác chạy song song không bị trộn bước.
  Future<T> record<T>(String label, Future<T> Function(UndoWriter w) body) {
    final current = Zone.current[_zoneKey];
    if (current is UndoWriter && identical(current.db, db)) {
      return body(current);
    }

    return db.transaction(() async {
      final w = UndoWriter._(db);
      final result = await runZoned(
        () => body(w),
        zoneValues: {_zoneKey: w},
      );
      await _commit(label, w);
      return result;
    });
  }

  Future<void> _commit(String label, UndoWriter w) async {
    final entries = <UndoEntriesCompanion>[];
    for (final t in w._touched.values) {
      final info = _table(t.table);
      final after = await _readRaw(db, info, t.key);
      final b = t.before == null ? null : jsonEncode(t.before);
      final a = after == null ? null : jsonEncode(after);
      if (a == b) continue;
      entries.add(UndoEntriesCompanion.insert(
        stepId: 0, // gán sau
        targetTable: t.table,
        rowKey: t.key,
        beforeJson: Value(b),
        afterJson: Value(a),
      ));
    }
    if (entries.isEmpty) return;

    // Bước mới → bỏ ngăn Làm lại.
    final redo = await (db.select(db.undoSteps)
          ..where((s) => s.undone.equals(true)))
        .get();
    if (redo.isNotEmpty) {
      final ids = redo.map((s) => s.id).toList();
      await (db.delete(db.undoEntries)..where((e) => e.stepId.isIn(ids))).go();
      await (db.delete(db.undoSteps)..where((s) => s.id.isIn(ids))).go();
    }

    final stepId = await db
        .into(db.undoSteps)
        .insert(UndoStepsCompanion.insert(
            label: label, createdAt: Value(DateTime.now())));
    await db.batch((b) => b.insertAll(db.undoEntries,
        [for (final e in entries) e.copyWith(stepId: Value(stepId))]));

    for (final e in entries) {
      await _enqueue(e.targetTable.value, e.rowKey.value);
    }
    await _trim();
  }

  /// Đưa hàng vào hàng đợi đồng bộ (gộp theo bảng + id).
  Future<void> _enqueue(String table, String rowId) async {
    if (!AppDatabase.syncedTables.contains(table)) return;
    await db.into(db.outbox).insert(
          OutboxCompanion.insert(targetTable: table, rowId: rowId),
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> _trim() async {
    final old = await (db.select(db.undoSteps)
          ..orderBy([(s) => OrderingTerm.desc(s.id)])
          ..limit(1 << 30, offset: maxSteps))
        .get();
    if (old.isEmpty) return;
    final ids = old.map((s) => s.id).toList();
    await (db.delete(db.undoEntries)..where((e) => e.stepId.isIn(ids))).go();
    await (db.delete(db.undoSteps)..where((s) => s.id.isIn(ids))).go();
  }

  /// Ghi của HỆ THỐNG (khớp trạng thái, hoàn kho…): vẫn đưa vào hàng đợi
  /// đồng bộ nhưng KHÔNG thành bước Hoàn tác — người dùng không thể vô tình
  /// hoàn tác một thao tác máy tự làm rồi đẩy bản cũ lên các máy khác.
  Future<T> system<T>(Future<T> Function(UndoWriter w) body) {
    final current = Zone.current[_zoneKey];
    if (current is UndoWriter && identical(current.db, db)) {
      return body(current);
    }
    return db.transaction(() async {
      final w = UndoWriter._(db);
      final result = await runZoned(() => body(w), zoneValues: {_zoneKey: w});
      for (final t in w._touched.values) {
        await _enqueue(t.table, t.key);
      }
      return result;
    });
  }

  /// Hoàn tác bước gần nhất. Trả về nhãn bước, hoặc null nếu không còn.
  /// Ném [UndoBlockedException] nếu dữ liệu đã đổi sau bước đó (thường do
  /// đồng bộ từ máy khác): hoàn tác lúc này sẽ ghi đè thay đổi mới hơn.
  Future<String?> undo() => _apply(undo: true);

  /// Làm lại bước vừa hoàn tác (cùng quy tắc chặn như [undo]).
  Future<String?> redo() => _apply(undo: false);

  Future<String?> _apply({required bool undo}) async {
    final blocked = await db.transaction(() async {
      final step = await (db.select(db.undoSteps)
            ..where((s) => s.undone.equals(!undo))
            ..orderBy([
              (s) => undo ? OrderingTerm.desc(s.id) : OrderingTerm.asc(s.id)
            ])
            ..limit(1))
          .getSingleOrNull();
      if (step == null) return null;
      final entries = await (db.select(db.undoEntries)
            ..where((e) => e.stepId.equals(step.id))
            ..orderBy([
              (e) => undo ? OrderingTerm.desc(e.id) : OrderingTerm.asc(e.id)
            ]))
          .get();
      if (entries.isEmpty) return const UndoBlockedException.locked();
      // Hàng hiện tại phải đúng như ngay sau bước này (bỏ qua mốc đồng bộ).
      for (final e in entries) {
        final now = await _readRaw(db, _table(e.targetTable), e.rowKey);
        final expect = undo ? e.afterJson : e.beforeJson;
        if (!_sameContent(now, expect)) {
          await _lock(step.id, undo: undo);
          return const UndoBlockedException.changed();
        }
      }
      for (final e in entries) {
        await _writeRaw(
            e.targetTable, e.rowKey, undo ? e.beforeJson : e.afterJson);
      }
      await (db.update(db.undoSteps)..where((s) => s.id.equals(step.id)))
          .write(UndoStepsCompanion(undone: Value(undo)));
      return step.label;
    });
    if (blocked is UndoBlockedException) throw blocked;
    return blocked as String?;
  }

  /// Khóa bước bị chặn: Hoàn tác → khóa bước này và mọi bước cũ hơn;
  /// Làm lại → bỏ cả ngăn Làm lại. (Giữ dòng trong Lịch sử, chỉ bỏ dữ liệu.)
  Future<void> _lock(int stepId, {required bool undo}) async {
    if (undo) {
      await (db.delete(db.undoEntries)
            ..where((e) => e.stepId.isSmallerOrEqualValue(stepId)))
          .go();
    } else {
      final redo = await (db.select(db.undoSteps)
            ..where((s) => s.undone.equals(true)))
          .get();
      final ids = redo.map((s) => s.id).toList();
      await (db.delete(db.undoEntries)..where((e) => e.stepId.isIn(ids))).go();
      await (db.delete(db.undoSteps)..where((s) => s.id.isIn(ids))).go();
    }
  }

  /// Hai bản chụp hàng giống nhau về NỘI DUNG (bỏ qua updated_at / synced_at).
  static bool _sameContent(Map<String, Object?>? now, String? json) {
    // "Không có hàng" = chưa tạo, hoặc đã bị Hoàn tác xóa mềm.
    if (json == null) {
      return now == null || now['deleted'] == 1 || now['deleted'] == true;
    }
    if (now == null) return false;
    final then = (jsonDecode(json) as Map).cast<String, Object?>();
    String norm(Map<String, Object?> m) => jsonEncode({
          for (final k in (m.keys.toList()..sort()))
            if (k != 'updated_at' && k != 'synced_at') k: m[k],
        });
    return norm(now) == norm(then);
  }

  /// Trạng thái nút Hoàn tác / Làm lại (stream, tự cập nhật). Bước đã bị
  /// khóa (không còn dữ liệu) không tính là hoàn tác được.
  Stream<UndoStackState> watchState() {
    final steps = db.undoSteps.actualTableName;
    final entries = db.undoEntries.actualTableName;
    return db
        .customSelect(
          'SELECT s.label AS label, s.undone AS undone, '
          'EXISTS(SELECT 1 FROM "$entries" e WHERE e.step_id = s.id) AS has '
          'FROM "$steps" s ORDER BY s.id',
          readsFrom: {db.undoSteps, db.undoEntries},
        )
        .watch()
        .map((rows) {
      final done = rows.where((r) => !r.read<bool>('undone')).toList();
      final undone = rows.where((r) => r.read<bool>('undone')).toList();
      final top = done.isEmpty ? null : done.last;
      return UndoStackState(
        undoLabel: top != null && top.read<bool>('has')
            ? top.read<String>('label')
            : null,
        redoLabel: undone.isEmpty ? null : undone.first.read<String>('label'),
      );
    });
  }

  /// Lịch sử thao tác (mới nhất trước).
  Stream<List<UndoStepRow>> watchHistory() => (db.select(db.undoSteps)
        ..orderBy([(s) => OrderingTerm.desc(s.id)]))
      .watch();

  TableInfo<Table, Object?> _table(String name) =>
      db.allTables.firstWhere((t) => t.actualTableName == name);

  Future<void> _writeRaw(String table, String key, String? json) async {
    await _enqueue(table, key);
    final info = _table(table);
    final pk = info.$primaryKey.single.name;
    final synced = AppDatabase.syncedTables.contains(table);
    if (json == null) {
      // Hàng chưa tồn tại trước bước này (thao tác tạo mới). Bảng đồng bộ:
      // XÓA MỀM để việc xóa cũng được đẩy lên Sheets; bảng cục bộ: xóa hẳn.
      await db.customUpdate(
        synced
            ? 'UPDATE "$table" SET "deleted" = 1 WHERE "$pk" = ?'
            : 'DELETE FROM "$table" WHERE "$pk" = ?',
        variables: [Variable<String>(key)],
        updates: {info},
        updateKind: synced ? UpdateKind.update : UpdateKind.delete,
      );
      await _stamp(db, info, key);
      return;
    }
    final data = (jsonDecode(json) as Map).cast<String, Object?>();
    final cols = data.keys.toList();
    await db.customInsert(
      'INSERT OR REPLACE INTO "$table" (${cols.map((c) => '"$c"').join(', ')}) '
      'VALUES (${List.filled(cols.length, '?').join(', ')})',
      variables: [for (final c in cols) _variable(data[c])],
      updates: {info},
    );
    // Bản khôi phục là thay đổi MỚI → không bị bản cũ trên Sheets ghi đè.
    await _stamp(db, info, key);
  }

  static Variable<Object> _variable(Object? v) => switch (v) {
        null => const Variable<Object>(null),
        final int i => Variable<int>(i),
        final double d => Variable<double>(d),
        final String s => Variable<String>(s),
        final bool b => Variable<bool>(b),
        final Uint8List u => Variable<Uint8List>(u),
        _ => Variable<String>(v.toString()),
      };
}

/// Mọi lần ghi (kể cả Hoàn tác / Làm lại) vào bảng đồng bộ: `updated_at` =
/// bây giờ, `synced_at` = NULL → bản trên máy là bản mới nhất cần đẩy lên.
Future<void> _stamp(
  AppDatabase db,
  TableInfo<Table, Object?> table,
  String id,
) async {
  if (!AppDatabase.syncedTables.contains(table.actualTableName)) return;
  await db.customUpdate(
    'UPDATE "${table.actualTableName}" '
    'SET "updated_at" = ?, "synced_at" = NULL WHERE "id" = ?',
    variables: [Variable<DateTime>(DateTime.now()), Variable<String>(id)],
    updates: {table},
    updateKind: UpdateKind.update,
  );
}

Future<Map<String, Object?>?> _readRaw(
  AppDatabase db,
  TableInfo<Table, Object?> table,
  String key,
) async {
  final pk = table.$primaryKey.single.name;
  final rows = await db.customSelect(
    'SELECT * FROM "${table.actualTableName}" WHERE "$pk" = ?',
    variables: [Variable<String>(key)],
  ).get();
  if (rows.isEmpty) return null;
  return Map<String, Object?>.of(rows.first.data);
}
