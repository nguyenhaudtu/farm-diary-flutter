/// Thứ tự pha phân thuốc / vật tư của một ca.
///
/// Lưu trong cột `mix` (JSON) của ca: `{"ord": [id dòng shift_items…]}`. Cột này
/// có sẵn trên Sheet nên thứ tự đi theo ca sang mọi máy; `createdAt` thì không.
abstract final class MixOrder {
  static const key = 'ord';

  static List<String> read(Map<String, Object?>? mix) => switch (mix?[key]) {
        final List<Object?> l => [for (final e in l) '$e'],
        _ => const [],
      };

  /// [mix] sau khi ghi thứ tự [ids]; các khóa khác giữ nguyên.
  static Map<String, Object?>? write(
      Map<String, Object?>? mix, List<String> ids) {
    final next = {...?mix}..remove(key);
    if (ids.length > 1) next[key] = ids;
    return next.isEmpty ? null : next;
  }

  /// Xếp [rows] theo thứ tự đã lưu; dòng chưa có trong thứ tự đứng cuối,
  /// giữ nguyên thứ tự đang có.
  static List<T> sort<T>(
      List<T> rows, Map<String, Object?>? mix, String Function(T) id) {
    final ord = read(mix);
    if (ord.isEmpty) return rows;
    final at = {for (var i = 0; i < ord.length; i++) ord[i]: i};
    final idx = [for (var i = 0; i < rows.length; i++) i]..sort((a, b) {
        final c = (at[id(rows[a])] ?? ord.length)
            .compareTo(at[id(rows[b])] ?? ord.length);
        return c != 0 ? c : a.compareTo(b);
      });
    return [for (final i in idx) rows[i]];
  }
}
