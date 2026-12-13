import 'dart:math' as math;

/// Giờ mặt trời (bình minh, nắng đỉnh, hoàng hôn) tính offline theo vị trí
/// (công thức NOAA). Mọi giờ là phút kể từ 0h giờ địa phương.
class SunTimes {
  const SunTimes({
    required this.sunrise,
    required this.noon,
    required this.sunset,
  });

  final int sunrise;
  final int noon;
  final int sunset;

  /// Độ dài ban ngày (phút).
  int get daylight => sunset - sunrise;

  static String hhmm(int minutes) {
    final m = minutes % 1440;
    return '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';
  }

  /// Vị trí mặc định (Buôn Ma Thuột, Tây Nguyên) khi vườn chưa khai báo.
  static const defaultLat = 12.667;
  static const defaultLng = 108.05;

  static SunTimes of(
    DateTime date, {
    double lat = defaultLat,
    double lng = defaultLng,
    double tz = 7,
  }) {
    final start = DateTime.utc(date.year, 1, 1);
    final n = DateTime.utc(date.year, date.month, date.day)
            .difference(start)
            .inDays +
        1;
    final g = 2 * math.pi / 365 * (n - 1);
    final eq = 229.18 *
        (0.000075 +
            0.001868 * math.cos(g) -
            0.032077 * math.sin(g) -
            0.014615 * math.cos(2 * g) -
            0.040849 * math.sin(2 * g));
    final decl = 0.006918 -
        0.399912 * math.cos(g) +
        0.070257 * math.sin(g) -
        0.006758 * math.cos(2 * g) +
        0.000907 * math.sin(2 * g) -
        0.002697 * math.cos(3 * g) +
        0.00148 * math.sin(3 * g);
    final latR = lat * math.pi / 180;
    final cosHa = math.cos(90.833 * math.pi / 180) /
            (math.cos(latR) * math.cos(decl)) -
        math.tan(latR) * math.tan(decl);
    final ha = math.acos(cosHa.clamp(-1.0, 1.0)) * 180 / math.pi;
    int local(double utcMin) => (utcMin + tz * 60).round();
    return SunTimes(
      sunrise: local(720 - 4 * (lng + ha) - eq),
      noon: local(720 - 4 * lng - eq),
      sunset: local(720 - 4 * (lng - ha) - eq),
    );
  }
}
