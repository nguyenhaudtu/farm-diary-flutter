import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/app_database.dart';

/// Cài đặt & trạng thái giao diện (bảng `settings`: id = khóa, value = JSON).
/// Ghi thẳng, không qua DbWrites.
///
/// Quy ước khóa: `app.*` (giao diện, cử chỉ), `garden.*` (vườn, ngưỡng tuổi
/// trái, nhắc tưới), `ui.*` (Nhật ký đang xem Tuần/Tháng, tab Tiền, lọc Kho,
/// khối đang mở…), `sys.*` (mốc chốt cuối ngày, đồng bộ).
/// Khóa `ui.*` và `sys.*` chỉ lưu trên máy, không đẩy lên Sheets.
class SettingsRepository {
  SettingsRepository(this.db);

  final AppDatabase db;

  static bool isLocalOnly(String key) =>
      key.startsWith('ui.') || key.startsWith('sys.');

  /// Giá trị JSON; giá trị thô do Sheets / bản PWA ghi (vd. Vườn sầu riêng) giữ nguyên dạng chuỗi.
  static Object? _decode(String raw) {
    try {
      return jsonDecode(raw);
    } on FormatException {
      return raw;
    }
  }

  Future<T?> get<T>(String key) async {
    final row = await (db.select(db.settings)
          ..where((s) => s.id.equals(key) & s.deleted.equals(false)))
        .getSingleOrNull();
    if (row == null) return null;
    final v = _decode(row.value);
    return v is T ? v : null;
  }

  Stream<T?> watch<T>(String key) => (db.select(db.settings)
        ..where((s) => s.id.equals(key) & s.deleted.equals(false)))
      .watchSingleOrNull()
      .map((row) {
        if (row == null) return null;
        final v = _decode(row.value);
        return v is T ? v : null;
      });

  /// Mọi khóa bắt đầu bằng [prefix]: khóa → giá trị JSON.
  Stream<Map<String, Object?>> watchPrefix(String prefix) =>
      (db.select(db.settings)
            ..where((s) => s.id.like('$prefix%') & s.deleted.equals(false)))
          .watch()
          .map((rows) => {for (final r in rows) r.id: _decode(r.value)});

  Future<void> set(String key, Object? value) => db.transaction(() async {
        if (!isLocalOnly(key)) db.writeGuard?.call();
        if (value == null) {
          // Xóa mềm để đồng bộ việc xóa.
          await (db.update(db.settings)..where((s) => s.id.equals(key))).write(
              SettingsCompanion(
                  deleted: const Value(true),
                  updatedAt: Value(DateTime.now()),
                  syncedAt: const Value(null)));
        } else {
          await db.into(db.settings).insertOnConflictUpdate(
                SettingsCompanion.insert(
                  id: key,
                  value: jsonEncode(value),
                  updatedAt: Value(DateTime.now()),
                  syncedAt: const Value(null),
                  deleted: const Value(false),
                ),
              );
        }
        if (!isLocalOnly(key)) {
          await db.into(db.outbox).insert(
                OutboxCompanion.insert(targetTable: 'settings', rowId: key),
                mode: InsertMode.insertOrReplace,
              );
        }
      });
}
