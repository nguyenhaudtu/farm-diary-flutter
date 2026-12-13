import '../models/farm_enums.dart';

/// Một dòng phân thuốc của ca (đã sắp theo thứ tự thêm).
class ShiftMix {
  const ShiftMix({required this.itemId, required this.qty});
  final String itemId;
  final double qty;
}

/// Dữ liệu tối thiểu của một ca để dò tổ hợp lặp lại.
class ShiftForSuggest {
  const ShiftForSuggest({
    required this.id,
    required this.date,
    required this.workTypes,
    required this.stage,
    required this.mix,
  });

  final String id;
  final DateTime date;
  final List<String> workTypes;
  final GrowthStage? stage;
  final List<ShiftMix> mix;
}

/// Gợi ý "Lưu thành công thức": tổ hợp phân thuốc đã dùng lặp lại.
class RecipeSuggestion {
  const RecipeSuggestion({
    required this.name,
    required this.kind,
    required this.stage,
    required this.items,
    required this.count,
    required this.shiftIds,
  });

  final String name;
  final RecipeKind kind;
  final GrowthStage? stage;

  /// (mã mặt hàng, liều) theo thứ tự của ca gần nhất.
  final List<({String itemId, double qty})> items;

  /// Số ca đã dùng đúng tổ hợp này.
  final int count;
  final List<String> shiftIds;
}

abstract final class RecipeSuggest {
  /// Loại công thức theo loại việc của ca.
  static RecipeKind kindOf(List<String> workTypes) {
    final codes = {for (final c in workTypes) WorkType.normalize(c)};
    if (codes.any(const {'phun_la', 'phun_than', 'xu_ly_benh'}.contains)) {
      return RecipeKind.phun;
    }
    if (codes.any(const {'bo_phan', 'tuoi_phan'}.contains)) {
      return RecipeKind.phan;
    }
    return RecipeKind.khac;
  }

  /// Nhóm các ca có CÙNG TẬP mặt hàng; lấy nhóm từ [minCount] ca trở lên mà
  /// chưa có công thức nào cùng tập mặt hàng ([existing]).
  static List<RecipeSuggestion> find({
    required List<ShiftForSuggest> shifts,
    required List<Set<String>> existing,
    required String Function(String itemId) itemName,
    int minCount = 2,
  }) {
    String keyOf(Iterable<String> ids) => (ids.toSet().toList()..sort()).join('|');
    final known = {for (final e in existing) keyOf(e)};
    final groups = <String, List<ShiftForSuggest>>{};
    for (final s in shifts) {
      if (s.mix.isEmpty) continue;
      (groups[keyOf(s.mix.map((m) => m.itemId))] ??= []).add(s);
    }
    final out = <RecipeSuggestion>[];
    groups.forEach((key, list) {
      if (list.length < minCount || known.contains(key)) return;
      final latest = list.reduce((a, b) => b.date.isAfter(a.date) ? b : a);
      // Gộp dòng trùng mặt hàng, giữ thứ tự xuất hiện đầu tiên.
      final qty = <String, double>{};
      for (final m in latest.mix) {
        qty[m.itemId] = (qty[m.itemId] ?? 0) + m.qty;
      }
      final names = [for (final id in qty.keys) itemName(id)];
      final head = names.take(3).join(' + ');
      final work = latest.workTypes.isEmpty
          ? ''
          : '${WorkType.labelOf(latest.workTypes.first)} · ';
      out.add(RecipeSuggestion(
        name: '$work$head${names.length > 3 ? ' …' : ''}',
        kind: kindOf(latest.workTypes),
        stage: latest.stage,
        items: [for (final e in qty.entries) (itemId: e.key, qty: e.value)],
        count: list.length,
        shiftIds: [for (final s in list) s.id],
      ));
    });
    out.sort((a, b) => b.count.compareTo(a.count));
    return out;
  }
}
