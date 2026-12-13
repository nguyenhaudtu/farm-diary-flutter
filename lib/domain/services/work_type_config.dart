import 'dart:convert';

import '../../core/format/vn_text.dart';
import '../models/farm_enums.dart';

/// Cấu hình loại công việc của chủ vườn (khóa `app.workTypes`).
class WorkTypeConfig {
  const WorkTypeConfig({
    this.custom = const {},
    this.renamed = const {},
    this.hidden = const {},
  });

  /// Loại việc tự thêm: mã → nhãn (theo thứ tự thêm).
  final Map<String, String> custom;

  /// Loại việc có sẵn đã đổi tên: mã → nhãn.
  final Map<String, String> renamed;

  /// Mã ẩn khỏi danh sách chọn (có sẵn hoặc tự thêm).
  final Set<String> hidden;

  /// Mã mới cho nhãn [label] (`x_` + không dấu), không trùng mã đang có.
  String newCode(String label) {
    final base = 'x_${VnText.fold(label).replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '')}';
    var code = base == 'x_' ? 'x_loai' : base;
    var n = 2;
    while (custom.containsKey(code) || WorkType.tryCode(code) != null) {
      code = '${base}_${n++}';
    }
    return code;
  }

  /// Nhãn đã có (không phân biệt hoa thường) — chặn thêm trùng.
  bool hasLabel(String label, {String? except}) {
    final l = label.trim().toLowerCase();
    for (final t in WorkType.values) {
      if (t.code != except && (renamed[t.code] ?? t.label).toLowerCase() == l) {
        return true;
      }
    }
    return custom.entries
        .any((e) => e.key != except && e.value.toLowerCase() == l);
  }

  WorkTypeConfig add(String label) =>
      WorkTypeConfig(custom: {...custom, newCode(label.trim()): label.trim()}, renamed: renamed, hidden: hidden);

  /// Đổi tên loại có sẵn hoặc tự thêm.
  WorkTypeConfig rename(String code, String label) {
    final l = label.trim();
    if (custom.containsKey(code)) {
      return WorkTypeConfig(custom: {...custom, code: l}, renamed: renamed, hidden: hidden);
    }
    final builtIn = WorkType.tryCode(code);
    final r = {...renamed};
    if (builtIn == null || l == builtIn.label) {
      r.remove(code);
    } else {
      r[code] = l;
    }
    return WorkTypeConfig(custom: custom, renamed: r, hidden: hidden);
  }

  WorkTypeConfig toggleHidden(String code) => WorkTypeConfig(
        custom: custom,
        renamed: renamed,
        hidden: hidden.contains(code) ? ({...hidden}..remove(code)) : {...hidden, code},
      );

  /// Chỉ loại tự thêm mới xóa được (loại có sẵn chỉ ẩn). Ca cũ giữ nguyên mã.
  WorkTypeConfig remove(String code) => WorkTypeConfig(
        custom: {...custom}..remove(code),
        renamed: renamed,
        hidden: {...hidden}..remove(code),
      );

  String toJsonString() => jsonEncode({
        'custom': [for (final e in custom.entries) {'code': e.key, 'label': e.value}],
        'renamed': renamed,
        'hidden': hidden.toList(),
      });

  factory WorkTypeConfig.parse(Object? raw) {
    try {
      final m = raw is String ? jsonDecode(raw) : raw;
      if (m is! Map) return const WorkTypeConfig();
      return WorkTypeConfig(
        custom: {
          for (final e in (m['custom'] as List? ?? const []))
            if (e is Map && '${e['code']}'.isNotEmpty) '${e['code']}': '${e['label']}',
        },
        renamed: {
          for (final e in (m['renamed'] as Map? ?? const {}).entries) '${e.key}': '${e.value}',
        },
        hidden: {for (final e in (m['hidden'] as List? ?? const [])) '$e'},
      );
    } catch (_) {
      return const WorkTypeConfig();
    }
  }

  /// Đưa vào [WorkTypeRegistry] để mọi chỗ hiển thị nhãn dùng chung.
  void apply() {
    WorkTypeRegistry.custom = Map.of(custom);
    WorkTypeRegistry.renamed = Map.of(renamed);
    WorkTypeRegistry.hidden = Set.of(hidden);
  }
}