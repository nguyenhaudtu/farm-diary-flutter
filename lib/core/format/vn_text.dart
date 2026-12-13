/// So khớp chữ tiếng Việt không phân biệt dấu / hoa thường:
/// "Lân Văn Điển" ≈ "lan van dien".
abstract final class VnText {
  static const Map<String, String> _base = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };

  static final Map<int, int> _map = {
    for (final e in _base.entries)
      for (final r in e.value.runes) r: e.key.codeUnitAt(0),
  };

  /// Chữ thường, bỏ dấu, gộp khoảng trắng.
  static String fold(String s) {
    final out = StringBuffer();
    var space = false;
    for (final r in s.toLowerCase().runes) {
      // Dấu tổ hợp (chuỗi đã tách NFD) → bỏ.
      if (r >= 0x0300 && r <= 0x036F) continue;
      if (r == 0x20 || r == 0x09 || r == 0x0A) {
        space = out.isNotEmpty;
        continue;
      }
      if (space) {
        out.write(' ');
        space = false;
      }
      out.writeCharCode(_map[r] ?? r);
    }
    return out.toString();
  }

  /// [query] (đã hoặc chưa bỏ dấu) có nằm trong [text] không.
  static bool contains(String text, String query) {
    final q = fold(query);
    return q.isEmpty || fold(text).contains(q);
  }

  /// Hai tên có thể là cùng một mặt hàng không (gợi ý tên trùng):
  /// trùng khi bỏ dấu/khoảng trắng; tên này chứa tên kia (≥ 4 ký tự);
  /// hoặc sai ≤ 1 ký tự (tên ≤ 6 ký tự) / ≤ 2 ký tự (tên dài hơn).
  static bool similar(String a, String b) {
    final x = fold(a).replaceAll(RegExp(r'[^a-z0-9]'), '');
    final y = fold(b).replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y) return true;
    final short = x.length < y.length ? x.length : y.length;
    final long = x.length < y.length ? y.length : x.length;
    if (short >= 4 && (x.contains(y) || y.contains(x))) return true;
    final limit = long <= 6 ? 1 : 2;
    if (long - short > limit) return false;
    return _distance(x, y, limit) <= limit;
  }

  /// Khoảng cách Levenshtein (dừng sớm khi vượt [limit]).
  static int _distance(String a, String b, int limit) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      var rowMin = cur[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        final v = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
            .reduce((p, q) => p < q ? p : q);
        cur[j] = v;
        if (v < rowMin) rowMin = v;
      }
      if (rowMin > limit) return rowMin;
      prev = cur;
    }
    return prev[b.length];
  }

  /// So sánh xếp theo chữ cái tiếng Việt (bỏ dấu), dùng cho tên, nhóm.
  static int compare(String a, String b) {
    final c = fold(a).compareTo(fold(b));
    return c != 0 ? c : a.compareTo(b);
  }
}
