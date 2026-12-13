import 'dart:convert';

/// Thông tin ủng hộ (`assets/donates/donate.json`, chủ dự án tự điền).
class DonateInfo {
  const DonateInfo({
    this.bank = '',
    this.holder = '',
    this.account = '',
    this.qr = '',
  });

  final String bank;
  final String holder;

  /// Số tài khoản (để nút Chép); trống thì ẩn nút, vẫn quét được mã QR.
  final String account;

  /// Đường dẫn ảnh mã QR trong assets.
  final String qr;

  bool get hasQr => qr.isNotEmpty;

  static DonateInfo parse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map) return const DonateInfo();
      String s(String k) => '${j[k] ?? ''}'.trim();
      return DonateInfo(
        bank: s('bank'),
        holder: s('holder'),
        account: s('account'),
        qr: s('qr'),
      );
    } on Object {
      return const DonateInfo();
    }
  }
}

/// Nhắc ủng hộ: lần mở app đầu tiên mỗi ngày, cho tới khi bấm "Tôi đã ủng hộ".
abstract final class DonateRules {
  /// Đã bấm "Tôi đã ủng hộ" (không nhắc nữa).
  static const kDone = 'ui.donate.done';

  /// Ngày đã nhắc gần nhất (`YYYY-MM-DD`).
  static const kShownDay = 'ui.donate.day';

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static bool due({
    required bool done,
    required String? shownDay,
    required DateTime now,
  }) =>
      !done && shownDay != dayKey(now);
}
