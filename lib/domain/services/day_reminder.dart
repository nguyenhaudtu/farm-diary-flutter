import '../../core/i18n/i18n.dart';
/// Nhắc ca làm hằng ngày: từ giờ nhắc (mặc định 22:00), nếu hôm nay còn ca
/// Chưa làm / Đang làm thì mở danh sách cập nhật nhanh (mỗi ngày một lần) và
/// báo bằng thông báo hệ thống.
abstract final class DayReminder {
  static const hour = 22;
  static const defaultMinutes = hour * 60;

  /// "2026-11-30" — khóa ngày đã nhắc.
  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// "22:00" từ số phút trong ngày.
  static String hhmm(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutes % 60).toString().padLeft(2, '0')}';

  /// Có nên nhắc ngay bây giờ không. [shownDay] = khóa ngày đã nhắc gần nhất.
  static bool due({
    required DateTime now,
    required String? shownDay,
    required int pendingToday,
    int minutes = defaultMinutes,
  }) =>
      now.hour * 60 + now.minute >= minutes &&
      shownDay != dayKey(now) &&
      pendingToday > 0;

  /// Lần nhắc kế tiếp (hẹn giờ khi app đang mở).
  static DateTime nextAt(DateTime now, {int minutes = defaultMinutes}) {
    final t = DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    return t.isAfter(now) ? t : t.add(const Duration(days: 1));
  }

  /// Thời điểm hẹn thông báo hệ thống: lần nhắc kế tiếp, nhưng nếu đó là
  /// hôm nay mà hôm nay không còn ca nào chờ thì dời sang ngày mai (đỡ làm
  /// phiền). Tính lại mỗi khi mở app, đổi ca hoặc đổi cài đặt.
  static DateTime scheduleTarget({
    required DateTime now,
    required int pendingToday,
    int minutes = defaultMinutes,
  }) {
    final next = nextAt(now, minutes: minutes);
    final today = dayKey(now) == dayKey(next);
    return today && pendingToday == 0 ? next.add(const Duration(days: 1)) : next;
  }

  static String notificationBody(int pendingToday) => pendingToday > 0
      ? 'Hôm nay còn {0} ca chưa cập nhật. Bấm để xem.'.trf([pendingToday])
      : 'Đến giờ cập nhật ca làm hôm nay. Bấm để xem.'.tr;
}
