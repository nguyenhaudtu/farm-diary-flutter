import 'package:intl/intl.dart';

import '../i18n/i18n.dart';

/// Định dạng chuẩn Việt Nam: dấu chấm phân cách nghìn, dấu phẩy thập phân,
/// ngày dd/MM/yyyy, tiền tệ hậu tố "đ".
class VnFormat {
  const VnFormat._();

  static final NumberFormat _int = NumberFormat('#,##0', 'vi');
  static final NumberFormat _dec = NumberFormat('#,##0.##', 'vi');
  static final NumberFormat _compact1 = NumberFormat('#,##0.#', 'vi');

  static final DateFormat _ddMMyyyy = DateFormat('dd/MM/yyyy');
  static final DateFormat _ddMMyy = DateFormat('dd/MM/yy');
  static final DateFormat _ddMM = DateFormat('dd/MM');
  static final DateFormat _hhmm = DateFormat('HH:mm');

  // ---------------- Số & tiền ----------------

  /// 1234567 → "1.234.567"
  static String number(num value) =>
      value is int || value == value.roundToDouble()
          ? _int.format(value)
          : _dec.format(value);

  /// 1234567 → "1.234.567 đ"
  static String money(num value) => '${_int.format(value.round())} đ';

  /// Rút gọn: 400000 → "400k đ", 1300000 → "1,3tr đ", 1,2e9 → "1,2 tỷ đ".
  static String moneyCompact(num value) {
    final v = value.abs();
    final sign = value < 0 ? '-' : '';
    if (v >= 1e9) return '$sign${_compact1.format(v / 1e9)} ${I18n.lang == AppLang.vi ? 'tỷ' : 'B'} đ';
    if (v >= 1e6) return '$sign${_compact1.format(v / 1e6)}${I18n.lang == AppLang.vi ? 'tr' : 'M'} đ';
    if (v >= 1e3) return '$sign${_compact1.format(v / 1e3)}k đ';
    return '$sign${_int.format(v)} đ';
  }

  /// "1.234.567" / "1.234.567 đ" → 1234567. Trả về null nếu rỗng.
  static int? parseMoney(String text) {
    final digits = text.replaceAll(RegExp(r'[^0-9-]'), '');
    if (digits.isEmpty || digits == '-') return null;
    return int.tryParse(digits);
  }

  // ---------------- Ngày ----------------

  /// 26/11/2026
  static String date(DateTime d) => styled(d, dateStyle);

  /// Kiểu hiển thị ngày đang dùng (đặt từ Cài đặt › Định dạng).
  static String dateStyle = 'dmy';

  /// Các kiểu ngày chọn được: mã, nhãn.
  static const dateStyles = <(String, String)>[
    ('dmy', 'dd/mm/yyyy'),
    ('dmy-', 'dd-mm-yyyy'),
    ('ymd', 'yyyy-mm-dd'),
    ('dm', 'dd/mm'),
    ('dmyy', 'd/m/yy'),
  ];

  /// Ngày theo kiểu [code] (không phụ thuộc cài đặt hiện tại).
  static String styled(DateTime d, String code) {
    String p2(int n) => n.toString().padLeft(2, '0');
    return switch (code) {
      'dmy-' => '${p2(d.day)}-${p2(d.month)}-${d.year}',
      'ymd' => '${d.year}-${p2(d.month)}-${p2(d.day)}',
      'dm' => '${p2(d.day)}/${p2(d.month)}',
      'dmyy' => '${d.day}/${d.month}/${p2(d.year % 100)}',
      _ => _ddMMyyyy.format(d),
    };
  }

  /// 26/11/26
  static String dateShort(DateTime d) => _ddMMyy.format(d);

  /// 26/11
  static String dayMonth(DateTime d) => switch (dateStyle) {
        'dmy-' => _ddMM.format(d).replaceAll('/', '-'),
        _ => _ddMM.format(d),
      };

  /// 07:30
  static String time(DateTime d) => _hhmm.format(d);

  static List<String> get _weekdayShort =>
      ['T2'.tr, 'T3'.tr, 'T4'.tr, 'T5'.tr, 'T6'.tr, 'T7'.tr, 'CN'.tr];
  static List<String> get _weekdayLong => [
    'Thứ Hai'.tr,
    'Thứ Ba'.tr,
    'Thứ Tư'.tr,
    'Thứ Năm'.tr,
    'Thứ Sáu'.tr,
    'Thứ Bảy'.tr,
    'Chủ Nhật'.tr,
  ];

  /// T2 … CN
  static String weekdayShort(DateTime d) => _weekdayShort[d.weekday - 1];

  /// Thứ Hai … Chủ Nhật
  static String weekdayLong(DateTime d) => _weekdayLong[d.weekday - 1];

  /// "Thứ Năm, 26/11/2026"
  static String fullDate(DateTime d) => '${weekdayLong(d)}, ${date(d)}';

  /// "Tháng 11/2026"
  static String monthYear(DateTime d) => 'Tháng {0}/{1}'.trf([d.month, d.year]);

  /// Nhãn tương đối: Hôm nay / Hôm qua / Ngày mai / T5 26/11
  static String relativeDay(DateTime d, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final diff = _dateOnly(d).difference(today).inDays;
    return switch (diff) {
      0 => 'Hôm nay'.tr,
      -1 => 'Hôm qua'.tr,
      1 => 'Ngày mai'.tr,
      _ => '${weekdayShort(d)} ${dayMonth(d)}',
    };
  }

  /// Thứ Hai đầu tuần (tuần VN bắt đầu từ Thứ Hai).
  static DateTime startOfWeek(DateTime d) =>
      _dateOnly(d).subtract(Duration(days: d.weekday - 1));

  /// "Tuần này" / "Tuần trước" / "dd/MM – dd/MM/yy"
  static String weekLabel(DateTime weekStart, {DateTime? now}) {
    final thisWeek = startOfWeek(now ?? DateTime.now());
    final diff = _dateOnly(weekStart).difference(thisWeek).inDays ~/ 7;
    if (diff == 0) return 'Tuần này'.tr;
    if (diff == -1) return 'Tuần trước'.tr;
    if (diff == 1) return 'Tuần sau'.tr;
    final end = weekStart.add(const Duration(days: 6));
    return '${dayMonth(weekStart)} – ${dateShort(end)}';
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
