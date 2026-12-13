import '../models/farm_enums.dart';
import 'today_rules.dart';
import '../../core/i18n/i18n.dart';

/// Mốc tính ngày của một mục Cẩm nang.
enum GuideAnchor {
  bloom('bloom', 'Ngày làm bông'),
  pollination('pollination', 'Ngày xổ nhụy');

  const GuideAnchor(this.code, this._label);
  final String code;
  final String _label;
  String get label => _label.tr;

  static GuideAnchor? fromCode(String? code) =>
      values.where((a) => a.code == code).firstOrNull;
}

/// Một mục Cẩm nang (thuần dữ liệu, tách khỏi bảng để dễ kiểm thử).
class GuideEntry {
  const GuideEntry({
    required this.id,
    required this.stage,
    required this.anchor,
    required this.fromDay,
    required this.toDay,
    required this.task,
    required this.suggestion,
  });

  final String id;
  final GrowthStage? stage;
  final GuideAnchor? anchor;
  final int? fromDay;
  final int? toDay;
  final String task;
  final String suggestion;
}

abstract final class GuideRules {
  /// "Ngày 21–45 sau xổ nhụy", "Từ ngày 90 sau xổ nhụy"; không mốc → "Cả giai đoạn".
  static String windowLabel(GuideEntry e) {
    final a = e.anchor;
    if (a == null || (e.fromDay == null && e.toDay == null)) {
      return 'Cả giai đoạn'.tr;
    }
    final since = a == GuideAnchor.bloom ? 'sau làm bông'.tr : 'sau xổ nhụy'.tr;
    final f = e.fromDay, t = e.toDay;
    if (f != null && t != null) {
      return f == t ? 'Ngày {0} {1}'.trf([f, since]) : 'Ngày {0}–{1} {2}'.trf([f, t, since]);
    }
    if (f != null) return 'Từ ngày {0} {1}'.trf([f, since]);
    return 'Đến ngày {0} {1}'.trf([t, since]);
  }

  /// Ngày hiện tại của mục theo mốc (null nếu chu kỳ chưa khai báo mốc đó).
  static int? dayOf(GuideAnchor a, CycleStatus? c) =>
      a == GuideAnchor.bloom ? c?.daysSinceBloom : c?.fruitAge;

  /// Mục đến hạn trong [ahead] ngày tới (kể cả đang diễn ra). Mục không có mốc
  /// ngày thì không tính (chỉ hiện theo giai đoạn).
  static bool dueSoon(GuideEntry e, CycleStatus? c, {int ahead = 7}) {
    final a = e.anchor;
    if (a == null || (e.fromDay == null && e.toDay == null)) return false;
    final d = dayOf(a, c);
    if (d == null) return false;
    final from = e.fromDay ?? -1000000;
    final to = e.toDay ?? 1000000;
    return d + ahead >= from && d <= to;
  }

  /// Đang diễn ra hôm nay (không tính sắp tới).
  static bool activeNow(GuideEntry e, CycleStatus? c) {
    final a = e.anchor;
    if (a == null) return false;
    final d = dayOf(a, c);
    if (d == null) return false;
    return d >= (e.fromDay ?? -1000000) && d <= (e.toDay ?? 1000000);
  }

  /// Thứ tự trong giai đoạn: có mốc ngày theo ngày bắt đầu, mục cả giai đoạn trước.
  static int compare(GuideEntry a, GuideEntry b) {
    final fa = a.anchor == null ? -1 : (a.fromDay ?? 0);
    final fb = b.anchor == null ? -1 : (b.fromDay ?? 0);
    final c = fa.compareTo(fb);
    return c != 0 ? c : a.task.compareTo(b.task);
  }

  /// Mẫu ban đầu (chỉnh được): gợi ý chung, chủ vườn sửa theo kinh nghiệm.
  static const defaults = <(GrowthStage, GuideAnchor?, int?, int?, String, String)>[
    (GrowthStage.phucHoi, null, null, null, 'Tỉa cành, dọn vườn',
        'Cắt cành sâu bệnh, cành khô, cành vượt; dọn lá và cỏ quanh gốc.'),
    (GrowthStage.phucHoi, null, null, null, 'Bón phân hữu cơ, cải tạo đất',
        'Bón phân chuồng hoai, vôi nếu đất chua; phun phòng nấm bệnh sau thu hoạch.'),
    (GrowthStage.tichTru, null, null, null, 'Bón phân tích trữ dinh dưỡng',
        'Bón theo chương trình của vườn, tưới đủ ẩm để cây hấp thu.'),
    (GrowthStage.tichTru, null, null, null, 'Theo dõi nước trước xử lý ra hoa',
        'Xem dự báo mưa; giảm tưới theo kế hoạch xử lý ra hoa của vườn.'),
    (GrowthStage.nuoiBong, GuideAnchor.bloom, 1, 30, 'Quét bông, kiểm tra bông',
        'Quan sát bông, loại bông yếu hoặc sâu bệnh; giữ vườn thông thoáng.'),
    (GrowthStage.nuoiBong, GuideAnchor.pollination, 0, 7, 'Hỗ trợ thụ phấn',
        'Hạn chế phun thuốc mạnh vào giờ nở hoa; ghi lại ngày xổ nhụy vào chu kỳ.'),
    (GrowthStage.nuoiTrai, GuideAnchor.pollination, 21, 45, 'Tỉa trái',
        'Chọn giữ trái đều, đẹp; bỏ trái méo, trái sâu bệnh.'),
    (GrowthStage.nuoiTrai, GuideAnchor.pollination, 45, 60, 'Cột trái, chống cành',
        'Cột trái vào cành chắc; chống cành mang nhiều trái.'),
    (GrowthStage.nuoiTrai, GuideAnchor.pollination, 60, 90, 'Bón nuôi trái',
        'Bón bổ sung kali và trung vi lượng theo chương trình của vườn.'),
    (GrowthStage.vaoCom, GuideAnchor.pollination, 90, 105, 'Chuẩn bị thu hoạch',
        'Kiểm tra thời gian cách ly của thuốc đã dùng (xem cảnh báo ở Hôm nay).'),
    (GrowthStage.thuHoach, GuideAnchor.pollination, 105, 120, 'Thu hoạch theo đợt',
        'Kiểm tra độ chín, cắt trái theo đợt; ghi đợt thu hoạch ở Tiền › Thống kê.'),
  ];
}
