/// Các danh mục nghiệp vụ dùng chung giữa domain và Drift.
///
/// Mỗi danh mục có `code` = ĐÚNG mã bản PWA / Google Sheets đang dùng
/// (lưu xuống DB và đồng bộ), `label` = nhãn hiển thị.
library;

import '../../core/i18n/i18n.dart';

/// Danh mục có mã lưu trữ.
abstract interface class Coded {
  String get code;
}

/// Tra danh mục theo mã; mã lạ → [fallback] (hoặc lỗi nếu không có).
T byCode<T extends Coded>(List<T> values, String code, {T? fallback}) {
  for (final v in values) {
    if (v.code == code) return v;
  }
  if (fallback != null) return fallback;
  throw ArgumentError.value(code, 'code', 'không thuộc ${T.toString()}');
}

/// Giai đoạn sinh trưởng (6 giai đoạn, ánh xạ mã cũ).
enum GrowthStage implements Coded {
  phucHoi('phuc_hoi', 'Phục hồi'),
  tichTru('tich_tru', 'Tích trữ dinh dưỡng'),
  nuoiBong('nuoi_bong', 'Nuôi bông xổ nhụy'),
  nuoiTrai('nuoi_trai', 'Nuôi trái'),
  vaoCom('vao_com', 'Vào cơm'),
  thuHoach('thu_hoach', 'Thu hoạch');

  const GrowthStage(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;

  static const _legacy = {
    'coi1': 'phuc_hoi',
    'coi2': 'phuc_hoi',
    'tao_mam': 'tich_tru',
    'lam_bong': 'tich_tru',
    'cat': 'thu_hoach',
  };

  static GrowthStage fromCode(String code) =>
      byCode(values, _legacy[code] ?? code, fallback: phucHoi);
}

/// 14 loại việc (bản PWA 121+), lưu theo mã trong `shifts.workTypes`.
enum WorkType implements Coded {
  boPhan('bo_phan', 'Bỏ phân'),
  tuoiPhan('tuoi_phan', 'Tưới phân'),
  tuoi('tuoi', 'Tưới'),
  phunLa('phun_la', 'Phun lá'),
  phunThan('phun_than', 'Phun thân cành'),
  xuLyBenh('xu_ly_benh', 'Xử lý cây bệnh'),
  danhCo('danh_co', 'Đánh cỏ'),
  tiaCanh('tia_canh', 'Tỉa cành'),
  donCanh('don_canh', 'Dọn cành'),
  donLa('don_la', 'Dọn lá'),
  quetBong('quet_bong', 'Quét bông'),
  cotCanh('cot_canh', 'Cột cành'),
  cotTrai('cot_trai', 'Cột trái'),
  suaChua('sua_chua', 'Sửa chữa');

  const WorkType(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;

  /// Mã cũ → mã mới (dữ liệu trước bản 121).
  static const legacy = {
    'bon_goc': 'bo_phan',
    'phan_goc': 'bo_phan',
    'phan_la': 'phun_la',
    'bvtv': 'phun_la',
    'phun_thuoc': 'phun_la',
  };

  static String normalize(String code) => legacy[code] ?? code;

  /// null nếu mã lạ (vd "don_dep" cũ giữ nguyên nhãn "Dọn dẹp").
  static WorkType? tryCode(String code) {
    final c = normalize(code);
    for (final v in values) {
      if (v.code == c) return v;
    }
    return null;
  }

  static WorkType? tryLabel(String label) {
    for (final v in values) {
      if (v._label == label || v.label == label) return v;
    }
    return null;
  }

  /// Nhãn hiển thị (chủ vườn có thể đổi tên ở Cài đặt).
  String get display => WorkTypeRegistry.renamed[code] ?? label;

  /// Nhãn hiển thị cho mã bất kỳ (kể cả mã cũ và loại việc tự thêm).
  static String labelOf(String code) =>
      tryCode(code)?.display ??
      WorkTypeRegistry.custom[code] ??
      (code == 'don_dep' ? 'Dọn dẹp' : WorkTypeRegistry.pretty(code));
}

/// Loại việc do chủ vườn chỉnh: tự thêm, đổi tên, ẩn (Cài đặt → Ứng dụng →
/// Loại công việc). Nạp từ khóa pp.workTypes khi mở app / khi đổi.
abstract final class WorkTypeRegistry {
  /// Mã → nhãn của loại việc tự thêm (theo thứ tự thêm).
  static Map<String, String> custom = {};

  /// Mã có sẵn đã đổi tên.
  static Map<String, String> renamed = {};

  /// Mã bị ẩn khỏi danh sách chọn khi thêm ca.
  static Set<String> hidden = {};

  static String pretty(String code) {
    final c = code.startsWith('x_') ? code.substring(2) : code;
    final s = c.replaceAll('_', ' ').trim();
    return s.isEmpty ? code : s[0].toUpperCase() + s.substring(1);
  }
}

/// Loại phiếu kho (`stock_moves.type`).
enum StockMoveType implements Coded {
  /// Nhập: `qty` > 0, `unitCost` = giá nhập.
  nhap('nhap', 'Nhập kho'),

  /// Xuất: `qty` > 0, `unitCost` = giá BQ lúc xuất.
  xuat('xuat', 'Xuất kho'),

  /// Kiểm kê: `qty` = THỰC TẾ − SỔ SÁCH (có thể âm).
  dieuChinh('dieu_chinh', 'Kiểm kê');

  const StockMoveType(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

/// Mã nguồn phiếu kho (`stock_moves.source`). Phiếu theo ca: source = id ca.
abstract final class StockSource {
  /// Nhập khi tạo mặt hàng.
  static const nhapMoi = 'nhap_moi';

  /// Tồn đầu kỳ (không tính vào tiền mua).
  static const tonDau = 'ton_dau';

  /// Phiếu nhập/xuất/kiểm kê bấm tay.
  static const tay = 'tay';

  static const codes = {nhapMoi, tonDau, tay};

  /// Phiếu xuất tự sinh theo ca (source là id ca).
  static bool isShift(String? source) =>
      source != null && source.isNotEmpty && !codes.contains(source);
}

/// Chi phí khác (bản 207: tách Xăng / Dầu, giữ mã cũ "xang_dau").
enum ExpenseCategory implements Coded {
  dien('dien', 'Điện'),
  xang('xang', 'Xăng'),
  dau('dau', 'Dầu'),
  suaChua('sua_chua', 'Sửa chữa'),
  thueDat('thue_dat', 'Thuế đất'),
  laiVay('lai_vay', 'Lãi vay'),
  khac('khac', 'Khác'),
  xangDauCu('xang_dau', 'Xăng dầu');

  const ExpenseCategory(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

/// Kiểu công (`labor.kind`).
enum PayType implements Coded {
  ngay('ngay', 'Công ngày'),
  gio('gio', 'Theo giờ'),
  khoan('khoan', 'Khoán');

  const PayType(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

/// Loại khoản trả (`payments.type`).
enum PaymentType implements Coded {
  tra('tra', 'Trả công');

  const PaymentType(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

enum RecipeKind implements Coded {
  phun('phun', 'Pha thuốc phun'),
  phan('phan', 'Pha phân'),
  chePham('che_pham', 'Chế phẩm sinh học'),
  khac('khac', 'Khác');

  const RecipeKind(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

enum HarvestGrade implements Coded {
  a('A', 'Hàng A'),
  b('B', 'Hàng B'),
  c('C', 'Hàng C'),
  dat('Dat', 'Hàng Dạt'),
  kem('Kem', 'Hàng Kem');

  const HarvestGrade(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

/// Nhắc việc (`reminders.type`). `ke_hoach` = ca dự kiến (Chưa làm/Đang làm).
abstract final class ReminderType {
  static const keHoach = 'ke_hoach';
}

/// `reminders.status`.
enum ReminderStatus implements Coded {
  cho('cho', 'Đang chờ'),
  xong('xong', 'Đã xong');

  const ReminderStatus(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}
