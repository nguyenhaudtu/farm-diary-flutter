import 'dart:async';

import 'package:drift/drift.dart';

import '../local/app_database.dart';
import '../local/tables.dart';

/// Ghi xuống DB trong một giao dịch. Mọi thao tác ghi của repository PHẢI đi
/// qua writer này để đóng mốc `updated_at` và đưa hàng vào hàng đợi đồng bộ.
class DbWriter {
  DbWriter._(this.db);

  final AppDatabase db;
  final Map<String, String> _touched = {};

  void _mark(TableInfo<Table, Object?> table, String key) =>
      _touched['${table.actualTableName}|$key'] = table.actualTableName;

  /// Thêm mới hoặc ghi đè cả hàng.
  Future<void> upsert<T extends HasId, D>(
    TableInfo<T, D> table,
    String id,
    Insertable<D> row,
  ) async {
    _mark(table, id);
    await db.into(table).insertOnConflictUpdate(row);
    await _stamp(db, table, id);
  }

  /// Sửa một số cột.
  Future<void> patch<T extends HasId, D>(
    TableInfo<T, D> table,
    String id,
    Insertable<D> changes,
  ) async {
    _mark(table, id);
    await (db.update(table)..where((t) => t.id.equals(id))).write(changes);
    await _stamp(db, table, id);
  }

  /// XÓA MỀM: `deleted = 1` (giữ hàng để đồng bộ việc xóa lên Sheets).
  /// Mọi truy vấn hiển thị / tính toán đều bỏ qua hàng đã xóa mềm.
  Future<void> delete<T extends HasId, D>(TableInfo<T, D> table, String id) =>
      deleteAny(table, id);

  /// Như [delete] nhưng nhận bảng bất kỳ (xóa hàng loạt theo tên bảng).
  Future<void> deleteAny(TableInfo<Table, Object?> table, String id) async {
    _mark(table, id);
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

/// Chạy các thao tác ghi trong một giao dịch rồi đưa các hàng đã chạm vào
/// hàng đợi đồng bộ (gộp theo bảng + id).
class DbWrites {
  DbWrites(this.db);

  final AppDatabase db;

  static final Object _zoneKey = Object();

  /// Gọi lồng nhau (repo gọi repo) thì gộp vào giao dịch ngoài cùng — theo
  /// Zone, nên hai thao tác chạy song song không bị trộn.
  Future<T> run<T>(Future<T> Function(DbWriter w) body) {
    final current = Zone.current[_zoneKey];
    if (current is DbWriter && identical(current.db, db)) {
      return body(current);
    }
    return db.transaction(() async {
      final w = DbWriter._(db);
      final result = await runZoned(() => body(w), zoneValues: {_zoneKey: w});
      for (final e in w._touched.entries) {
        await _enqueue(e.value, e.key.substring(e.value.length + 1));
      }
      return result;
    });
  }

  Future<void> _enqueue(String table, String rowId) async {
    if (!AppDatabase.syncedTables.contains(table)) return;
    await db.into(db.outbox).insert(
          OutboxCompanion.insert(targetTable: table, rowId: rowId),
          mode: InsertMode.insertOrReplace,
        );
  }
}

/// Mọi lần ghi vào bảng đồng bộ: `updated_at` = bây giờ, `synced_at` = NULL
/// → bản trên máy là bản mới nhất cần đẩy lên.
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
