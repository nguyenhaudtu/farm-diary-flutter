import 'package:farm_diary/ui/widgets/share_pie.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('phần trăm luôn cộng đủ 100', () {
    expect(SharePie.percents([1, 1, 1]), [34, 33, 33]);
    expect(SharePie.percents([0, 0]), [0, 0]);
    for (final v in [
      [7, 5, 3, 1],
      [999, 1],
      [1, 2, 3, 4, 5, 6, 7],
    ]) {
      expect(SharePie.percents(v).reduce((a, b) => a + b), 100);
    }
  });
}
