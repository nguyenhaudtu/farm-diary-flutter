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

  test('ngày ảnh mặt hàng theo phiếu nhập', () {
    final a = DateTime(2026, 11, 23), b = DateTime(2026, 12, 20);
    final edited = DateTime(2027, 1, 1, 9);
    DateTime at(DateTime? added, [List<DateTime>? r]) =>
        PhotoDates.ofItem(added, r ?? [b, a], edited);
    expect(at(DateTime(2026, 11, 25)), a);
    expect(at(b), b);
    expect(at(DateTime(2026, 11, 1)), a, reason: 'thêm trước mọi phiếu');
    expect(at(null), a, reason: 'không rõ ngày thêm');
    expect(at(DateTime(2026, 11, 25), []), DateTime(2026, 11, 25));
    expect(at(null, []), DateTime(2027, 1, 1));
  });

  test('đọc ngày ghi trong ảnh, bỏ ngày giả năm 2000', () {
    expect(PhotoDates.added({'shotDate': '2026-11-25'}), DateTime(2026, 11, 25));
    expect(PhotoDates.added({'shotDate': '25/11/2026'}), DateTime(2026, 11, 25));
    expect(PhotoDates.added({'shotDate': '2000-01-01'}), isNull);
    expect(PhotoDates.added({}), isNull);
    final ts = DateTime(2026, 12, 4, 15).millisecondsSinceEpoch;
    expect(PhotoDates.added({'shotDate': '2000-01-01', 'ts': ts}),
        DateTime(2026, 12, 4));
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
