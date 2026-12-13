import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../repositories/settings_repository.dart';
import 'backup_service.dart' show BackupException;

/// Xuất / nhập CÀI ĐẶT (không gồm dữ liệu vườn): tùy chọn giao diện lưu trên
/// máy (SharedPreferences) và các khóa trong bảng `settings`.
/// KHÔNG chứa địa chỉ Web App, mã khóa đồng bộ và các khóa hệ thống (`sys.*`).
class SettingsPortService {
  SettingsPortService(this.prefs, this.repo);

  final SharedPreferences prefs;
  final SettingsRepository repo;

  static const format = 'farm-diary-settings';
  static const version = 1;

  static String fileName(DateTime d) =>
      'farm-diary-cai-dat-${d.year}${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}.json';

  static bool _skip(String key) => key.startsWith('sys.');

  Future<String> export({DateTime? now}) async {
    final p = <String, Object?>{
      for (final k in prefs.getKeys())
        if (!_skip(k)) k: prefs.get(k),
    };
    final rows = await repo.db.select(repo.db.settings).get();
    final s = <String, String>{
      for (final r in rows)
        if (!r.deleted && !_skip(r.id)) r.id: r.value,
    };
    return const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'version': version,
      'createdAt': (now ?? DateTime.now()).toIso8601String(),
      'prefs': p,
      'settings': s,
    });
  }

  /// Số khóa trong file, ném [BackupException] nếu không đúng định dạng.
  static int inspect(String json) {
    final m = _parse(json);
    return ((m['prefs'] as Map?)?.length ?? 0) +
        ((m['settings'] as Map?)?.length ?? 0);
  }

  static Map<String, Object?> _parse(String json) {
    try {
      final m = jsonDecode(json);
      if (m is Map<String, Object?> && m['format'] == format) return m;
    } on FormatException {
      // rơi xuống lỗi bên dưới
    }
    throw BackupException('Không phải file cài đặt của Farm Diary.');
  }

  /// Áp dụng cài đặt từ file; trả số khóa đã nhập.
  Future<int> import(String json) async {
    final m = _parse(json);
    var n = 0;
    final p = m['prefs'];
    if (p is Map) {
      for (final e in p.entries) {
        final k = '${e.key}', v = e.value;
        if (_skip(k)) continue;
        switch (v) {
          case bool():
            await prefs.setBool(k, v);
          case int():
            await prefs.setInt(k, v);
          case double():
            await prefs.setDouble(k, v);
          case String():
            await prefs.setString(k, v);
          case List():
            await prefs.setStringList(k, v.map((x) => '$x').toList());
          default:
            continue;
        }
        n++;
      }
    }
    final s = m['settings'];
    if (s is Map) {
      for (final e in s.entries) {
        final k = '${e.key}';
        if (_skip(k)) continue;
        Object? v;
        try {
          v = jsonDecode('${e.value}');
        } on FormatException {
          v = '${e.value}';
        }
        await repo.set(k, v);
        n++;
      }
    }
    return n;
  }
}
