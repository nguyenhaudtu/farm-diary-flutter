import 'dart:math' as math;
import '../../core/i18n/i18n.dart';

/// Âm lịch Việt Nam (múi giờ +7) theo thuật toán của Hồ Ngọc Đức.
class LunarDate {
  const LunarDate({
    required this.day,
    required this.month,
    required this.year,
    required this.leap,
    required this.jd,
  });

  final int day;
  final int month;

  /// Năm âm lịch (vd 2026 = Bính Ngọ).
  final int year;
  final bool leap;

  /// Số ngày Julian của ngày dương tương ứng.
  final int jd;

  static const _can = [
    'Giáp', 'Ất', 'Bính', 'Đinh', 'Mậu', 'Kỷ', 'Canh', 'Tân', 'Nhâm', 'Quý',
  ];
  static const _chi = [
    'Tý', 'Sửu', 'Dần', 'Mão', 'Thìn', 'Tỵ', 'Ngọ', 'Mùi', 'Thân', 'Dậu',
    'Tuất', 'Hợi',
  ];

  String get canChiYear => '${_can[(year + 6) % 10]} ${_chi[(year + 8) % 12]}';

  String get canChiMonth =>
      '${_can[(year * 12 + month + 3) % 10]} ${_chi[(month + 1) % 12]}';

  String get canChiDay => '${_can[(jd + 9) % 10]} ${_chi[(jd + 1) % 12]}';

  /// "15/10" hoặc "15/10 nhuận".
  String get shortText => '$day/$month${leap ? ' nhuận' : ''}';

  static LunarDate fromSolar(DateTime d, {double tz = 7}) {
    final jd = _jdFromDate(d.day, d.month, d.year);
    final k = ((jd - 2415021.076998695) / 29.530588853).floor();
    var monthStart = _newMoonDay(k + 1, tz);
    if (monthStart > jd) monthStart = _newMoonDay(k, tz);
    var a11 = _lunarMonth11(d.year, tz);
    var b11 = a11;
    int lunarYear;
    if (a11 >= monthStart) {
      lunarYear = d.year;
      a11 = _lunarMonth11(d.year - 1, tz);
    } else {
      lunarYear = d.year + 1;
      b11 = _lunarMonth11(d.year + 1, tz);
    }
    final lunarDay = jd - monthStart + 1;
    final diff = ((monthStart - a11) / 29).floor();
    var leap = false;
    var lunarMonth = diff + 11;
    if (b11 - a11 > 365) {
      final leapDiff = _leapMonthOffset(a11, tz);
      if (diff >= leapDiff) {
        lunarMonth = diff + 10;
        if (diff == leapDiff) leap = true;
      }
    }
    if (lunarMonth > 12) lunarMonth -= 12;
    if (lunarMonth >= 11 && diff < 4) lunarYear -= 1;
    return LunarDate(
      day: lunarDay,
      month: lunarMonth,
      year: lunarYear,
      leap: leap,
      jd: jd,
    );
  }

  // --------------------------------------------------------------- thiên văn

  static int _jdFromDate(int dd, int mm, int yy) {
    final a = (14 - mm) ~/ 12;
    final y = yy + 4800 - a;
    final m = mm + 12 * a - 3;
    var jd = dd + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
    if (jd < 2299161) {
      jd = dd + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - 32083;
    }
    return jd;
  }

  static double _newMoon(int k) {
    const dr = math.pi / 180;
    final t = k / 1236.85;
    final t2 = t * t;
    final t3 = t2 * t;
    var jd1 = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3;
    jd1 += 0.00033 * math.sin((166.56 + 132.87 * t - 0.009173 * t2) * dr);
    final m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
    final mpr = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
    final f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
    var c1 = (0.1734 - 0.000393 * t) * math.sin(m * dr) +
        0.0021 * math.sin(2 * dr * m);
    c1 = c1 - 0.4068 * math.sin(mpr * dr) + 0.0161 * math.sin(dr * 2 * mpr);
    c1 = c1 - 0.0004 * math.sin(dr * 3 * mpr);
    c1 = c1 + 0.0104 * math.sin(dr * 2 * f) - 0.0051 * math.sin(dr * (m + mpr));
    c1 = c1 - 0.0074 * math.sin(dr * (m - mpr)) + 0.0004 * math.sin(dr * (2 * f + m));
    c1 = c1 - 0.0004 * math.sin(dr * (2 * f - m)) - 0.0006 * math.sin(dr * (2 * f + mpr));
    c1 = c1 + 0.0010 * math.sin(dr * (2 * f - mpr)) + 0.0005 * math.sin(dr * (2 * mpr + m));
    final deltat = t < -11
        ? 0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
        : -0.000278 + 0.000265 * t + 0.000262 * t2;
    return jd1 + c1 - deltat;
  }

  /// Kinh độ Mặt Trời (radian, 0…2π) tại ngày Julian [jdn].
  static double sunLongitude(double jdn) {
    const dr = math.pi / 180;
    final t = (jdn - 2451545.0) / 36525;
    final t2 = t * t;
    final m = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
    final l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
    var dl = (1.914600 - 0.004817 * t - 0.000014 * t2) * math.sin(dr * m);
    dl += (0.019993 - 0.000101 * t) * math.sin(dr * 2 * m) +
        0.000290 * math.sin(dr * 3 * m);
    var l = (l0 + dl) * dr;
    l = l - math.pi * 2 * (l / (math.pi * 2)).floor();
    return l;
  }

  static int _sunLong12(int dayNumber, double tz) =>
      (sunLongitude(dayNumber - 0.5 - tz / 24) / math.pi * 6).floor();

  static int _newMoonDay(int k, double tz) => (_newMoon(k) + 0.5 + tz / 24).floor();

  static int _lunarMonth11(int yy, double tz) {
    final off = _jdFromDate(31, 12, yy) - 2415021;
    final k = (off / 29.530588853).floor();
    var nm = _newMoonDay(k, tz);
    if (_sunLong12(nm, tz) >= 9) nm = _newMoonDay(k - 1, tz);
    return nm;
  }

  static int _leapMonthOffset(int a11, double tz) {
    final k = ((a11 - 2415021.076998695) / 29.530588853 + 0.5).floor();
    var i = 1;
    var arc = _sunLong12(_newMoonDay(k + i, tz), tz);
    int last;
    do {
      last = arc;
      i++;
      arc = _sunLong12(_newMoonDay(k + i, tz), tz);
    } while (arc != last && i < 14);
    return i - 1;
  }
}

/// 24 tiết khí theo kinh độ Mặt Trời (mỗi tiết 15°).
class SolarTerm {
  const SolarTerm(this._name, this.index);
  final String _name;
  String get name => _name.tr;


  /// 0 = Xuân phân (0°) … 23 = Kinh trập (345°).
  final int index;

  static const names = [
    'Xuân phân', 'Thanh minh', 'Cốc vũ', 'Lập hạ', 'Tiểu mãn', 'Mang chủng',
    'Hạ chí', 'Tiểu thử', 'Đại thử', 'Lập thu', 'Xử thử', 'Bạch lộ',
    'Thu phân', 'Hàn lộ', 'Sương giáng', 'Lập đông', 'Tiểu tuyết', 'Đại tuyết',
    'Đông chí', 'Tiểu hàn', 'Đại hàn', 'Lập xuân', 'Vũ thủy', 'Kinh trập',
  ];

  static int _indexOn(DateTime d, double tz) {
    final jd = LunarDate._jdFromDate(d.day, d.month, d.year);
    // Tiết khí tính theo NGÀY chứa thời điểm Mặt Trời qua kinh độ (xét lúc 24h
    // địa phương), khớp lịch vạn niên: Tiểu tuyết 22/11, Đại tuyết 07/12/2026.
    final deg = LunarDate.sunLongitude(jd + 0.5 - tz / 24) * 180 / math.pi;
    return (deg / 15).floor() % 24;
  }

  /// Tiết khí đang diễn ra ở ngày [d] (từ ngày vào tiết đến hết ngày trước tiết kế).
  /// Ngày bắt đầu của tiết khí đang diễn ra tại [d].
  static DateTime startOf(DateTime d, {double tz = 7}) {
    final cur = _indexOn(d, tz);
    var day = DateTime(d.year, d.month, d.day);
    for (var i = 0; i < 20; i++) {
      final prev = DateTime(day.year, day.month, day.day - 1);
      if (_indexOn(prev, tz) != cur) break;
      day = prev;
    }
    return day;
  }

  static SolarTerm on(DateTime d, {double tz = 7}) {
    final i = _indexOn(d, tz);
    return SolarTerm(names[i], i);
  }

  /// Tiết kế tiếp và số ngày còn lại (≥ 1).
  static (SolarTerm term, int days) next(DateTime d, {double tz = 7}) {
    final cur = _indexOn(d, tz);
    for (var n = 1; n <= 20; n++) {
      final day = DateTime(d.year, d.month, d.day + n);
      final i = _indexOn(day, tz);
      if (i != cur) return (SolarTerm(names[i], i), n);
    }
    final i = (cur + 1) % 24;
    return (SolarTerm(names[i], i), 15);
  }
}
