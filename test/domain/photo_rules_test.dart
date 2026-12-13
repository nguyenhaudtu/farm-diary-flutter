import 'package:farm_diary/domain/models/photo.dart';
import 'package:farm_diary/domain/services/photo_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Photo ph(String id, DateTime d, PhotoSource s, {String tag = ''}) => Photo(
      id: id,
      date: d,
      label: id,
      colorValue: 0xFF336633,
      source: s,
      tag: tag,
    );

void main() {
  final now = DateTime(2026, 11, 26);
  final photos = [
    ph('a', DateTime(2026, 11, 26), PhotoSource.pesticide, tag: 'Bao bì'),
    ph('b', DateTime(2026, 11, 26), PhotoSource.supply, tag: 'Hóa đơn'),
    ph('c', DateTime(2026, 11, 24), PhotoSource.shift),
    ph('d', DateTime(2026, 11, 10), PhotoSource.pesticide, tag: 'Nhãn sau'),
    ph('e', DateTime(2026, 10, 30), PhotoSource.shift),
  ];

  test('lọc theo nguồn và nhãn', () {
    expect(PhotoRules.filter(photos).length, 5);
    expect(
        PhotoRules.filter(photos, kind: PhotoKindFilter.pesticide)
            .map((p) => p.id),
        ['a', 'd']);
    expect(PhotoRules.filter(photos, kind: PhotoKindFilter.shift).length, 2);
    expect(
        PhotoRules.filter(photos,
                kind: PhotoKindFilter.pesticide, tag: 'Bao bì')
            .map((p) => p.id),
        ['a']);
  });

  test('danh sách nhãn đang có, không rỗng, không trùng', () {
    expect(PhotoRules.tags(photos), ['Bao bì', 'Hóa đơn', 'Nhãn sau']);
  });

  test('xem theo Ngày: mới trước, nhãn Hôm nay', () {
    final g = PhotoRules.group(photos, now: now);
    expect(g.length, 4);
    expect(g.first.label, 'Hôm nay');
    expect(g.first.photos.length, 2);
    expect(g.last.start, DateTime(2026, 10, 30));
  });

  test('xem theo Tuần (Thứ Hai) và Tháng', () {
    final w = PhotoRules.group(photos, mode: PhotoGroupMode.week, now: now);
    expect(w.map((g) => g.start), [
      DateTime(2026, 11, 23),
      DateTime(2026, 11, 9),
      DateTime(2026, 10, 26),
    ]);
    expect(w.first.label, 'Tuần này');
    expect(w.first.photos.map((p) => p.id).toSet(), {'a', 'b', 'c'});

    final m = PhotoRules.group(photos, mode: PhotoGroupMode.month, now: now);
    expect(m.map((g) => g.label), ['Tháng 11/2026', 'Tháng 10/2026']);
    expect(m.first.photos.length, 4);
  });

  test('cũ nhất trước đảo cả nhóm lẫn ảnh', () {
    final g = PhotoRules.group(photos,
        mode: PhotoGroupMode.month, newestFirst: false, now: now);
    expect(g.first.label, 'Tháng 10/2026');
    expect(g.last.photos.last.date, DateTime(2026, 11, 26));
  });
}
