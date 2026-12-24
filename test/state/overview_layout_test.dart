import 'package:farm_diary/state/layout/overview_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hai widget Nhỏ ghép một hàng, Nhỏ lẻ nằm trái', () {
    final r = ovPack(const [
      OvItem('a', OvSize.s),
      OvItem('b', OvSize.s),
      OvItem('c', OvSize.s),
      OvItem('d', OvSize.m),
    ], 300);
    expect(r[0].top, r[1].top);
    expect(r[1].left, greaterThan(r[0].right));
    expect(r[2].left, 0);
    expect(r[2].width, r[0].width);
    expect(r[3].width, 300);
    expect(r[3].top, r[2].bottom + kOvGap);
  });

  test('màn lớn: 3 cột bằng nhau, thẳng hàng, không đè nhau', () {
    expect([ovColumns(500), ovColumns(700), ovColumns(1100)], [1, 2, 3]);
    final items = OvLayoutState.defaults.pages.expand((p) => p).toList();
    final g = ovGrid(items, 3, fill: true);
    // Cao vùng xem 700: lưới kín đúng 700, không phải cuộn.
    final r = ovGridRects(g.slots, 1224, 3, ovRowHeight(g.rows, 700));
    expect(r[2].width, 400);
    expect([r[0].left, r[2].left, r[3].left], [0, 412, 824]);
    expect({r[0].top, r[1].top, r[2].top, r[3].top}, {0.0});
    // Cả 3 cột đều chạm đáy.
    for (final x in [0.0, 412.0, 824.0]) {
      final low = r
          .where((e) => e.left == x)
          .map((e) => e.bottom)
          .reduce((a, b) => a > b ? a : b);
      expect(low, closeTo(ovRowHeight(g.rows, 700) * g.rows + kOvGap * (g.rows - 1), 0.01));
    }
    for (var i = 0; i < r.length; i++) {
      for (var k = i + 1; k < r.length; k++) {
        expect(r[i].overlaps(r[k]), isFalse);
      }
    }
  });

  test('đọc bố cục: bỏ mã lạ, mã mới vào danh sách ẩn', () {
    final s = OvLayoutState.parse(
        '{"pages":[[{"id":"cost","s":2},{"id":"zzz","s":0},{"id":"cost","s":0}]],"hidden":["stock"]}');
    expect(s.pages.single.map((e) => e.id), ['cost']);
    expect(s.pages.single.single.size, OvSize.l);
    expect(s.hidden, contains('stock'));
    expect(s.hidden, contains('harvest'));
    expect(s.hidden.contains('cost'), false);
  });

  test('ghi rồi đọc lại giữ nguyên', () {
    final j = OvLayoutState.defaults.toJson();
    final back = OvLayoutState.parse(
        '{"pages":${_enc(j['pages'])},"hidden":[]}');
    expect(back.pages.length, 2);
    expect(back.hidden, isEmpty);
  });
}

String _enc(Object? o) {
  if (o is List) return '[${o.map(_enc).join(',')}]';
  if (o is Map) {
    return '{${o.entries.map((e) => '"${e.key}":${_enc(e.value)}').join(',')}}';
  }
  if (o is String) return '"$o"';
  return '$o';
}
