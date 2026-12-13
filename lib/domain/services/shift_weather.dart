import '../../core/i18n/i18n.dart';
/// Thời tiết ghi cho ca làm. Để trống = lấy theo dữ liệu Open-Meteo.
enum ShiftWeather {
  sunny('nang', 'Nắng / Trời trong',
      'Trời quang hoặc nắng, không mưa (bỏ nhãn Mưa tự động theo Open-Meteo).'),
  cloudy('may', 'Có mây / Nhiều mây',
      'Mây xuất hiện rải rác hoặc che phủ bầu trời.'),
  overcast('am_u', 'Âm u', 'Bầu trời xám xịt, mây dày và ánh sáng yếu.'),
  rain('mua', 'Mưa', 'Mưa lớn, mưa nhỏ, mưa vừa hay mưa dầm đều chọn Mưa.'),
  storm('giong_bao', 'Giông bão',
      'Kèm theo mây đen dày, gió mạnh, sấm chớp và mưa lớn.'),
  windy('co_gio', 'Có gió',
      'Không khí chuyển động rõ rệt, từ gió nhẹ đến gió giật mạnh.'),
  fog('suong_mu', 'Sương mù',
      'Hơi nước ngưng tụ gần mặt đất làm giảm tầm nhìn, thường gặp vào sáng sớm hoặc chiều tối.');

  const ShiftWeather(this.code, this._label, this.hint);
  final String code;
  final String _label;
  String get label => _label.tr;
  final String hint;

  /// Có mưa (Mưa hoặc Giông bão) → hiện nhãn cạnh tên ca.
  bool get isRain => this == rain || this == storm;

  /// Mưa từ [rainMm] (Open-Meteo) trở lên coi là ngày mưa khi chưa chọn tay.
  static const autoRainMm = 1.0;

  /// Đọc giá trị đã lưu (nhãn, mã, hoặc chữ tự do của bản cũ có từ "mưa").
  static ShiftWeather? parse(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    if (s.isEmpty) return null;
    for (final w in values) {
      if (w.code == s ||
          w.label.toLowerCase() == s ||
          w._label.toLowerCase() == s) {
        return w;
      }
    }
    if (s.contains('nắng') || s.contains('trời trong') || s.contains('quang')) return sunny;
    if (s.contains('giông') || s.contains('giong')) return storm;
    if (s.contains('mưa') || s.contains('mua')) return rain;
    if (s.contains('sương') || s.contains('suong')) return fog;
    if (s.contains('âm u') || s.contains('am u')) return overcast;
    if (s.contains('mây') || s.contains('may')) return cloudy;
    if (s.contains('gió') || s.contains('gio')) return windy;
    return null;
  }

  /// Thời tiết dùng để hiển thị: chọn tay (kể cả Nắng = không mưa), hoặc
  /// mưa theo Open-Meteo.
  static ShiftWeather? effective(String? stored, double? rainMm) =>
      parse(stored) ?? ((rainMm ?? 0) >= autoRainMm ? rain : null);
}