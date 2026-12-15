import 'package:farm_diary/ui/pages/settings/garden_sections.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Google Maps: tọa độ → ghim; tên nơi → tìm; trống → bản đồ', () {
    expect(mapsUrl(12.667, 108.05, 'x').toString(),
        'https://www.google.com/maps/search/?api=1&query=12.667000%2C108.050000');
    expect(mapsUrl(null, null, ' Buôn Ma Thuột ').queryParameters['query'],
        'Buôn Ma Thuột');
    expect(mapsUrl(null, 1, '').toString(), 'https://www.google.com/maps/');
  });
}
