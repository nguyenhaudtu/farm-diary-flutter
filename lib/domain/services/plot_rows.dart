import 'dart:convert';

import 'tree_rules.dart';

/// Một hàng cây trong lô: số cây, năm trồng (không bắt buộc).
class PlotRowSpec {
  const PlotRowSpec(this.count, [this.year]);

  final int count;
  final int? year;

  PlotRowSpec copyWith({int? count, int? year, bool clearYear = false}) =>
      PlotRowSpec(count ?? this.count, clearYear ? null : (year ?? this.year));

  Map<String, Object?> toJson() => {'n': count, if (year != null) 'y': year};

  @override
  bool operator ==(Object other) =>
      other is PlotRowSpec && other.count == count && other.year == year;

  @override
  int get hashCode => Object.hash(count, year);

  @override
  String toString() => 'PlotRowSpec($count, $year)';
}

/// Sơ đồ hàng của lô (cột `plots.treeRows`, JSON `[{"n":30,"y":2019}, …]`).
abstract final class PlotRows {
  /// Giới hạn để tránh nhập nhầm (lô thực tế vài chục hàng).
  static const maxRows = 300;
  static const maxPerRow = 1000;

  static List<PlotRowSpec> decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final e in list)
          if (e is Map && e['n'] is num && (e['n'] as num) > 0)
            PlotRowSpec((e['n'] as num).toInt(),
                e['y'] is num ? (e['y'] as num).toInt() : null),
      ];
    } on FormatException {
      return const [];
    }
  }

  /// Rỗng → null (lô không dùng sơ đồ hàng).
  static String? encode(List<PlotRowSpec> rows) => rows.isEmpty
      ? null
      : jsonEncode([for (final r in rows) r.toJson()]);

  static int total(List<PlotRowSpec> rows) =>
      rows.fold(0, (s, r) => s + r.count);

  /// Tạo nhanh [rows] hàng × [perRow] cây, cùng năm trồng.
  static List<PlotRowSpec> grid(int rows, int perRow, [int? year]) => [
        for (var i = 0; i < rows.clamp(0, maxRows); i++)
          PlotRowSpec(perRow.clamp(1, maxPerRow), year),
      ];

  /// Gộp theo năm trồng (null = chưa rõ năm), năm cũ trước.
  static List<(int? year, int rows, int trees)> byYear(List<PlotRowSpec> rows) {
    final m = <int?, (int, int)>{};
    for (final r in rows) {
      final (n, t) = m[r.year] ?? (0, 0);
      m[r.year] = (n + 1, t + r.count);
    }
    final keys = m.keys.toList()
      ..sort((a, b) => (a ?? 9999).compareTo(b ?? 9999));
    return [for (final k in keys) (k, m[k]!.$1, m[k]!.$2)];
  }

  /// Cây kinh doanh / cây tơ theo sơ đồ hàng; hàng chưa rõ năm trồng tính là
  /// cây kinh doanh (như lô chưa khai báo theo năm).
  static TreeCounts counts(List<PlotRowSpec> rows,
      {required DateTime now, int matureAge = TreeRules.defaultMatureAge}) {
    var mature = 0;
    var young = 0;
    for (final r in rows) {
      if (r.year == null || TreeRules.age(r.year!, now) >= matureAge) {
        mature += r.count;
      } else {
        young += r.count;
      }
    }
    return TreeCounts(mature, young);
  }
}
