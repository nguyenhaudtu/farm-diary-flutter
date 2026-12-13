import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/app_database.dart';

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class RestoreResult {
  const RestoreResult(this.tables, this.rows);
  final int tables;
  final int rows;
}

class WipePreview {
  const WipePreview({
    required this.shifts,
    required this.items,
    required this.images,
    required this.pending,
    required this.rows,
  });
  final int shifts;
  final int items;
  final int images;

  /// Bản ghi chưa đẩy lên Sheet.
  final int pending;
  final int rows;
}

/// Sao lưu / phục hồi toàn bộ dữ liệu cục bộ dạng JSON.
///
/// - Giữ nguyên giá trị đang lưu trong SQLite (ngày dạng chuỗi ISO, cờ 0/1,
///   ảnh dạng base64) nên phục hồi chính xác từng cột, kể cả cột cục bộ.
/// - KHÔNG chứa địa chỉ Web App và mã khóa đồng bộ (`sys.sync.*`): hai giá
///   trị này do chủ vườn tự nhập trên từng máy.
class BackupService {
  BackupService(this.db);

  final AppDatabase db;

  static const format = 'farm-diary-backup';
  static const version = 1;

  /// Bảng đưa vào bản sao lưu (17 bảng đồng bộ + bảng cục bộ dữ liệu).
  static List<String> get tables => [
        ...AppDatabase.syncedTables,
        'plot_tree_groups',
        'image_blobs',
      ];

  static const _blobColumns = {'full', 'thumb'};

  static bool _secret(String table, Map<String, Object?> row) =>
      table == 'settings' && '${row['id']}'.startsWith('sys.sync.');

  static String fileName(DateTime d) =>
      'farm-diary-sao-luu-${d.year}${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}.json';

  /// [images] = false: bỏ dữ liệu ảnh (file nhẹ, ảnh vẫn có trên Drive).
  Future<String> export({bool images = true, DateTime? now}) async {
    final data = <String, List<Map<String, Object?>>>{};
    for (final t in tables) {
      if (t == 'image_blobs' && !images) continue;
      final rows = await db.customSelect('SELECT * FROM "$t"').get();
      data[t] = [
        for (final r in rows)
          if (!_secret(t, r.data))
            {
              for (final e in r.data.entries)
                e.key: e.value is Uint8List
                    ? base64Encode(e.value as Uint8List)
                    : e.value,
            },
      ];
    }
    return jsonEncode({
      'format': format,
      'version': version,
      'createdAt': (now ?? DateTime.now()).toIso8601String(),
      'tables': data,
    });
  }

  /// Đọc nhanh số bản ghi trong file để hỏi xác nhận trước khi ghi đè.
  static ({int rows, DateTime? createdAt}) inspect(String json) {
    final m = _parse(json);
    final tables = (m['tables'] as Map).cast<String, Object?>();
    var n = 0;
    for (final v in tables.values) {
      if (v is List) n += v.length;
    }
    return (rows: n, createdAt: DateTime.tryParse('${m['createdAt']}'));
  }

  static Map<String, Object?> _parse(String json) {
    Object? m;
    try {
      m = jsonDecode(json);
    } catch (_) {
      throw BackupException('File không phải bản sao lưu hợp lệ.');
    }
    if (m is! Map || m['format'] != format || m['tables'] is! Map) {
      throw BackupException('File không phải bản sao lưu của Nhật ký nông nghiệp.');
    }
    if (m['version'] is num && (m['version'] as num) > version) {
      throw BackupException('Bản sao lưu từ phiên bản app mới hơn.');
    }
    return m.cast<String, Object?>();
  }

  /// Đếm dữ liệu trên máy để mô tả trước khi xóa (ca, mặt hàng, ảnh, bản ghi
  /// chưa đẩy lên Sheet — sẽ MẤT nếu xóa).
  Future<WipePreview> wipePreview() async {
    Future<int> count(String sql) async =>
        (await db.customSelect(sql).getSingle()).read<int>('n');
    var rows = 0;
    for (final t in db.allTables) {
      rows += await count('SELECT COUNT(*) AS n FROM "${t.actualTableName}"');
    }
    return WipePreview(
      shifts: await count('SELECT COUNT(*) AS n FROM shifts WHERE deleted = 0'),
      items: await count('SELECT COUNT(*) AS n FROM items WHERE deleted = 0'),
      images: await count('SELECT COUNT(*) AS n FROM image_blobs'),
      pending: await count('SELECT COUNT(*) AS n FROM outbox'),
      rows: rows,
    );
  }

  /// XÓA SẠCH dữ liệu trên máy này (mọi bảng, ảnh, lịch sử Hoàn tác, hàng đợi,
  /// cấu hình đồng bộ). Chỉ giữ tùy chọn giao diện `ui.*` của máy. Không đụng
  /// tới Google Sheets / Drive.
  Future<void> wipeAll() async {
    await db.transaction(() async {
      for (final t in db.allTables) {
        final name = t.actualTableName;
        await db.customStatement(name == 'settings'
            ? "DELETE FROM settings WHERE id NOT LIKE 'ui.%'"
            : 'DELETE FROM "$name"');
      }
      await db.customStatement('DELETE FROM sqlite_sequence');
    });
    db.markTablesUpdated(db.allTables);
  }

  /// Thay TOÀN BỘ dữ liệu trên máy bằng bản sao lưu (một giao dịch: lỗi thì
  /// giữ nguyên dữ liệu cũ). Hoàn tác bị xóa; mọi bản ghi được xếp vào hàng
  /// đợi để đồng bộ lại (máy chủ so `updatedAt` quyết định bản nào mới hơn).
  Future<RestoreResult> restore(String json) async {
    final m = _parse(json);
    final src = (m['tables'] as Map).cast<String, Object?>();
    var rows = 0;
    var tableCount = 0;
    await db.transaction(() async {
      for (final t in tables) {
        final list = src[t];
        if (list is! List) continue;
        final cols = {
          for (final c in await db
              .customSelect('PRAGMA table_info("$t")')
              .map((r) => r.read<String>('name'))
              .get())
            c,
        };
        if (t == 'settings') {
          await db.customStatement(
              "DELETE FROM settings WHERE id NOT LIKE 'sys.sync.%'");
        } else {
          await db.customStatement('DELETE FROM "$t"');
        }
        tableCount++;
        for (final r in list) {
          if (r is! Map) continue;
          final row = r.cast<String, Object?>();
          if (_secret(t, row)) continue;
          final names = [for (final k in row.keys) if (cols.contains(k)) k];
          if (names.isEmpty) continue;
          await db.customStatement(
            'INSERT OR REPLACE INTO "$t" (${names.map((n) => '"$n"').join(', ')}) '
            'VALUES (${List.filled(names.length, '?').join(', ')})',
            [
              for (final n in names)
                _blobColumns.contains(n) && t == 'image_blobs' && row[n] is String
                    ? base64Decode(row[n] as String)
                    : row[n],
            ],
          );
          rows++;
        }
      }
      // Dữ liệu trên máy đã thay bằng bản sao lưu → mốc tải cũ không còn đúng:
      // xóa để lần đồng bộ sau tải lại TOÀN BỘ Sheet (bản mới hơn trên Sheet
      // thắng theo updatedAt), không bỏ sót thay đổi sau thời điểm sao lưu.
      await db.customStatement(
          "DELETE FROM settings WHERE id = 'sys.sync.cursor'");
      await db.customStatement('DELETE FROM undo_entries');
      await db.customStatement('DELETE FROM undo_steps');
      await db.customStatement('DELETE FROM outbox');
      for (final t in AppDatabase.syncedTables) {
        if (t == 'settings') continue;
        await db.customStatement(
            'INSERT OR REPLACE INTO outbox (target_table, row_id) '
            'SELECT \'$t\', id FROM "$t"');
      }
      await db.customStatement('DELETE FROM sqlite_sequence WHERE name = \'outbox\'');
    });
    db.markTablesUpdated(db.allTables);
    return RestoreResult(tableCount, rows);
  }
}
