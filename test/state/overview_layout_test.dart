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
