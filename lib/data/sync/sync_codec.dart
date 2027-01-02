import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../../domain/models/shift.dart' show ShiftStatus;
import '../local/app_database.dart';

/// Một cột của bảng đồng bộ: tên trường (camelCase, đúng `Code12.gs`) và
/// tên cột SQLite.
enum SyncKind { date, boolean, integer, real, text }

class SyncColumn {
  const SyncColumn(this.field, this.sql, this.type, this.nullable, this.local,
      {this.hasDefault = false});

  final String field;
  final String sql;
  final SyncKind type;
  final bool nullable;

  /// Cột có giá trị mặc định trong SQLite (INSERT thiếu cột vẫn được).
  final bool hasDefault;

  /// Cột chỉ dùng trên máy: không gửi lên, và không bị ghi đè khi tải về.
  final bool local;
}

/// Chuyển hàng SQLite ⇄ bản ghi JSON của Apps Script.
///
/// - `updatedAt`: số mili-giây; các cột ngày khác: `YYYY-MM-DD` (+7).
/// - cột `j` (JSON) gửi dạng chuỗi JSON như đang lưu.
/// - `images`: bỏ khóa `local` khi gửi; khi tải về giữ lại `local` của máy
///   (`keepLoc`) cho các ảnh trùng id.
class SyncCodec {
  SyncCodec(this.db) {
    for (final t in db.allTables) {
      final name = t.actualTableName;
      if (!AppDatabase.syncedTables.contains(name)) continue;
      _infos[name] = t;
      _cols[name] = [
        for (final c in t.$columns)
          SyncColumn(
            _camel(c.$name),
            c.$name,
            _kind(c.type),
            c.$nullable,
            _localOnly.contains('$name.${_camel(c.$name)}') ||
                _alwaysLocal.contains(_camel(c.$name)),
            hasDefault: c.defaultValue != null,
          ),
      ];
    }
  }

  final AppDatabase db;

  /// Giá trị hợp lệ của `shifts.status` (tên enum ShiftStatus).
  static final shiftStatuses = {for (final s in ShiftStatus.values) s.name};

  /// Id ca vừa tải về mà bản trên Sheet chưa có trạng thái (dữ liệu cũ).
  final statusMissing = <String>{};

  /// Bản ghi tải về mà ghi xuống máy bị lỗi (`bảng/id: lý do`).
  final failures = <String>[];

  static String _short(Object e) {
    final s = '$e'.replaceAll('\n', ' ');
    return s.length > 120 ? '${s.substring(0, 120)}…' : s;
  }
  final _infos = <String, TableInfo>{};
  final _cols = <String, List<SyncColumn>>{};

  /// Cột kiểu j của Code12.gs: gửi / nhận dạng JSON thật (server tự stringify).
  static const _jsonCols = {
    'items.images', 'items.methods', 'shifts.workTypes', 'shifts.plotIds',
    'shifts.images', 'shifts.remind', 'shifts.mix', 'shifts.ser', 'recipes.lines',
    'plots.treeRows',
  };
  static const _nullWhenEmpty = {'shifts.mix', 'shifts.ser', 'plots.treeRows'};

  static const _alwaysLocal = {'createdAt', 'syncedAt'};
  static const _localOnly = {
    'items.qtyOnHand',
    'items.avgCost',
  };

  /// Cờ "đã trả công" (`labor.paidBy`) trên máy đã được đẩy lên Sheet
  /// (Apps Script ≥ 1.18). Chưa đẩy thì ô trống trên Sheet chưa có nghĩa là
  /// chưa trả: giữ cờ của máy.
  bool paidSynced = false;

  static SyncKind _kind(Object t) => t == DriftSqlType.dateTime
      ? SyncKind.date
      : t == DriftSqlType.bool
          ? SyncKind.boolean
          : t == DriftSqlType.int
              ? SyncKind.integer
              : t == DriftSqlType.double
                  ? SyncKind.real
                  : SyncKind.text;

  static String _camel(String sql) {
    final p = sql.split('_');
    return p.first +
        [for (final s in p.skip(1)) s.isEmpty ? '' : s[0].toUpperCase() + s.substring(1)]
            .join();
  }

  bool knows(String table) => _infos.containsKey(table);

  List<SyncColumn> columns(String table) => _cols[table] ?? const [];

  /// Đọc hàng [id] thành bản ghi gửi đi (null nếu không còn).
  Future<Map<String, Object?>?> read(String table, String id) async {
    final info = _infos[table];
    if (info == null) return null;
    final row = await db.customSelect(
      'SELECT * FROM "$table" WHERE id = ?',
      variables: [Variable.withString(id)],
      readsFrom: {info},
    ).getSingleOrNull();
    return row == null ? null : encode(table, row.data);
  }

  Map<String, Object?> encode(String table, Map<String, Object?> raw) {
    final out = <String, Object?>{};
    for (final c in columns(table)) {
      if (c.local) continue;
      final v = raw[c.sql];
      if (v == null) {
        out[c.field] = null;
      } else if (c.type == SyncKind.date) {
        final dt = v is int ? DateTime.fromMillisecondsSinceEpoch(v * 1000) : DateTime.parse('$v').toLocal();
        out[c.field] = c.field == 'updatedAt' ? dt.millisecondsSinceEpoch : ymd(dt);
      } else if (c.type == SyncKind.boolean) {
        out[c.field] = v == 1 || v == true;
      } else if (_jsonCols.contains('$table.${c.field}') && v is String) {
        out[c.field] = _jsonOut(c.field, v);
      } else {
        out[c.field] = v;
      }
    }
    return out;
  }

  static String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Chuỗi JSON đang lưu → giá trị JSON thật để gửi (`images` bỏ khóa `local`).
  static Object? _jsonOut(String field, String json) {
    try {
      final v = jsonDecode(json);
      if (field == 'images' && v is List) {
        return [
          for (final e in v)
            if (e is Map) ({...e}..remove('local')) else e,
        ];
      }
      return v;
    } catch (_) {
      return const [];
    }
  }
  /// Hợp `images` của server với `local` của máy.
  static String mergeLocal(String serverJson, String? localJson) {
    if (localJson == null || localJson.isEmpty) return serverJson;
    try {
      final mine = jsonDecode(localJson);
      final theirs = jsonDecode(serverJson);
      if (mine is! List || theirs is! List) return serverJson;
      final byId = {
        for (final e in mine)
          if (e is Map && e['local'] != null) '${e['id']}': e['local'],
      };
      return jsonEncode([
        for (final e in theirs)
          if (e is Map && byId.containsKey('${e['id']}'))
            {...e, 'local': byId['${e['id']}']}
          else
            e,
      ]);
    } catch (_) {
      return serverJson;
    }
  }

  // ------------------------------------------------------------- giải mã

  /// `updatedAt` từ số mili-giây / giây / chuỗi ISO.
  static DateTime? stampOf(Object? v) {
    if (v == null) return null;
    if (v is num) {
      final n = v.toInt();
      return DateTime.fromMillisecondsSinceEpoch(n > 100000000000 ? n : n * 1000);
    }
    return DateTime.tryParse('$v')?.toLocal();
  }

  /// Chuỗi lưu trong SQLite, đúng định dạng Drift (store_date_time_values_as_text).
  static String iso(DateTime d) {
    if (d.isUtc) return d.toIso8601String();
    final off = d.timeZoneOffset;
    final h = off.inHours.abs();
    final m = off.inMinutes.abs() - 60 * h;
    return '${d.toIso8601String()}${off.isNegative ? ' -' : ' +'}'
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static DateTime? _parseDay(Object? v) {
    if (v == null || '$v'.isEmpty) return null;
    if (v is num) {
      final d = DateTime.fromMillisecondsSinceEpoch(v.toInt());
      return DateTime(d.year, d.month, d.day);
    }
    final s = '$v';
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
    if (m != null) {
      return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    }
    final d = DateTime.tryParse(s)?.toLocal();
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }
  /// Ghi bản ghi [rec] của server vào máy. Trả `true` nếu đã ghi.
  /// Bỏ qua khi bản trên máy mới hơn (trừ [force]); không đụng cột cục bộ.
  Future<bool> apply(
    String table,
    Map<String, Object?> rec, {
    bool force = false,
    DateTime? now,
  }) async {
    final info = _infos[table];
    final id = rec['id'];
    if (info == null || id == null || '$id'.isEmpty) return false;
    if (table == 'settings' && _isLocalKey('$id')) return false;

    final existing = await db.customSelect(
      'SELECT * FROM "$table" WHERE id = ?',
      variables: [Variable.withString('$id')],
      readsFrom: {info},
    ).getSingleOrNull();
    final serverStamp = stampOf(rec['updatedAt']);
    final localRaw = existing?.data['updated_at'];
    final localStamp = localRaw == null ? null : stampOf(localRaw is int ? localRaw : '$localRaw');
    if (!force &&
        localStamp != null &&
        serverStamp != null &&
        !serverStamp.isAfter(localStamp)) {
      // Cũ hơn, hoặc CÙNG mốc = chính bản máy này vừa đẩy lên quay về:
      // giữ nguyên, khỏi ghi lại.
      return false;
    }

    final names = <String>[];
    final vars = <Variable>[];
    for (final c in columns(table)) {
      if (c.field == 'syncedAt') continue;
      Object? v;
      if (c.field == 'updatedAt') {
        v = iso(serverStamp ?? (now ?? DateTime.now()));
      } else if (c.local) {
        continue;
      } else if (table == 'shifts' && c.field == 'status') {
        // Trạng thái ca đồng bộ thật (Apps Script ≥ 1.15.0). Dữ liệu cũ chưa có
        // → tạm suy ra từ nhắc "ca dự kiến" sau khi tải ([statusMissing]).
        final s = '${rec['status'] ?? ''}';
        if (shiftStatuses.contains(s)) {
          v = s;
        } else {
          statusMissing.add('$id');
          if (existing != null) continue;
          v = 'done';
        }
      } else {
        if (!rec.containsKey(c.field)) continue;
        v = _decode(table, c, rec[c.field]);
        if (c.field == 'images' && v is String) {
          v = mergeLocal(v, existing?.data['images'] as String?);
        }
        if (v == null && !c.nullable) continue;
        if (table == 'labor' && c.field == 'paidBy') {
          if (v == '') v = null;
          if (v == null && !paidSynced) continue;
        }
      }
      names.add(c.sql);
      vars.add(_variable(v));
    }
    names.add('synced_at');
    vars.add(Variable.withString(iso(now ?? DateTime.now())));
    if (existing == null) {
      // Dòng mới mà Sheet để trống cột bắt buộc (vd phiếu kho cũ / đã xóa chỉ
      // còn id): trước đây làm đồng bộ báo lỗi mãi, giữ mốc cũ → mỗi lần lại
      // tải + ghi lại toàn bộ (rất nặng trên web).
      final missing = [
        for (final c in columns(table))
          if (!c.nullable && !c.hasDefault && !names.contains(c.sql)) c,
      ];
      // Đã xóa mà máy chưa từng có: không cần lưu gì cả.
      if (missing.isNotEmpty && _truthy(rec['deleted'])) return false;
      for (final c in missing) {
        switch (c.type) {
          // Số / bool trống → 0.
          case SyncKind.integer || SyncKind.real || SyncKind.boolean:
            names.add(c.sql);
            vars.add(_variable(0));
          // Ngày trống → ngày cập nhật của dòng.
          case SyncKind.date:
            final d = (serverStamp ?? now ?? DateTime.now()).toLocal();
            names.add(c.sql);
            vars.add(Variable.withString(iso(DateTime(d.year, d.month, d.day))));
          // Chữ bắt buộc (tên, mặt hàng…) trống vẫn báo lỗi.
          case SyncKind.text:
            break;
        }
      }
    }

    try {
      if (existing != null) {
        // Hàng đã có: UPDATE thẳng. (Không dùng INSERT … ON CONFLICT: SQLite
        // kiểm tra NOT NULL của phần INSERT trước, mà cột cục bộ như
        // shifts.status không được gửi kèm → mọi bản sửa ca từ máy khác bị
        // từ chối âm thầm.)
        final sets = [
          for (final n in names)
            if (n != 'id') '"$n" = ?',
        ].join(', ');
        await db.customUpdate(
          'UPDATE "$table" SET $sets WHERE id = ?',
          variables: [
            for (var i = 0; i < names.length; i++)
              if (names[i] != 'id') vars[i],
            Variable.withString('$id'),
          ],
          updates: {info},
          updateKind: UpdateKind.update,
        );
      } else {
        final cols = names.map((n) => '"$n"').join(', ');
        final marks = List.filled(names.length, '?').join(', ');
        await db.customInsert(
          'INSERT INTO "$table" ($cols) VALUES ($marks)',
          variables: vars,
          updates: {info},
        );
      }
      return true;
    } on Object catch (e) {
      // Bản ghi hỏng: không làm hỏng cả lần đồng bộ, nhưng GHI LẠI để báo
      // người dùng (không nuốt lỗi im lặng) và không dời mốc tải.
      debugPrint('Đồng bộ: bỏ qua $table/$id: $e');
      failures.add('$table/$id: ${_short(e)}');
      return false;
    }
  }

  static bool _truthy(Object? v) =>
      v == true || v == 1 || '$v'.toLowerCase() == 'true' || '$v' == '1';

  static bool _isLocalKey(String k) => k.startsWith('ui.') || k.startsWith('sys.');

  Object? _decode(String table, SyncColumn c, Object? v) {
    if (v == null) return null;
    final t = c.type;
    if (t == SyncKind.date) {
      final d = _parseDay(v);
      return d == null ? null : iso(d);
    }
    if (t == SyncKind.boolean) {
      if (v is bool) return v ? 1 : 0;
      if (v is num) return v != 0 ? 1 : 0;
      final s = '$v'.toLowerCase();
      return (s == 'true' || s == '1' || s == 'x') ? 1 : 0;
    }
    if (t == SyncKind.integer) {
      return v is num ? v.round() : int.tryParse('$v'.trim());
    }
    if (t == SyncKind.real) {
      return v is num ? v.toDouble() : double.tryParse('$v'.trim());
    }
    if (_jsonCols.contains('$table.${c.field}')) {
      if (v is String) return v;
      final empty = (v is List && v.isEmpty) || (v is Map && v.isEmpty);
      if (empty && _nullWhenEmpty.contains('$table.${c.field}')) return null;
      if (v is List && v.isEmpty && c.field == 'remind') return '{}';
      return jsonEncode(v);
    }
    if (v is List || v is Map) return jsonEncode(v);
    return '$v';
  }

  static Variable _variable(Object? v) => switch (v) {
        null => const Variable<Object>(null),
        int i => Variable.withInt(i),
        double d => Variable.withReal(d),
        String s => Variable.withString(s),
        _ => Variable.withString('$v'),
      };
}
