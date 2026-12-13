import 'package:farm_diary/domain/services/lunar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ngày bắt đầu tiết khí: đúng tiết, ngày trước đó là tiết khác', () {
    for (final d in [
      DateTime(2026, 11, 30),
      DateTime(2026, 12, 7),
      DateTime(2027, 2, 4),
      DateTime(2026, 6, 21),
    ]) {
      final start = SolarTerm.startOf(d);
      expect(start.isAfter(d), isFalse);
      expect(SolarTerm.on(start).name, SolarTerm.on(d).name);
      final before = DateTime(start.year, start.month, start.day - 1);
      expect(SolarTerm.on(before).name, isNot(SolarTerm.on(d).name));
      expect(d.difference(start).inDays, lessThan(17));
    }
    // 30/11/2026 thuộc Tiểu tuyết, bắt đầu ngày 22/11.
    final s = SolarTerm.startOf(DateTime(2026, 11, 30));
    expect(SolarTerm.on(DateTime(2026, 11, 30)).name, 'Tiểu tuyết');
    expect((s.month, s.day), (11, 22));
  });
}