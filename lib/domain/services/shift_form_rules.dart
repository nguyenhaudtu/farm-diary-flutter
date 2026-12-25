import '../../core/format/vn_text.dart';
import '../models/farm_enums.dart';

/// Đề xuất giai đoạn sinh trưởng cho ca (docs/02 mục 2):
/// tuổi trái (từ xổ nhụy) ≥ 120 ngày → Thu hoạch; ngược lại theo tháng thứ N
/// của vụ: 1–2 Phục hồi, 3–4 Tích trữ, 5–7 Nuôi bông xổ nhụy, 8–10 Nuôi trái,
/// ≥ 11 Vào cơm.
abstract final class StageSuggest {
  static const harvestAfterDays = 120;

  /// null khi chưa có dữ liệu vụ / chu kỳ để đề xuất.
  static GrowthStage? suggest({
    required DateTime date,
    DateTime? seasonStart,
    DateTime? pollinationDate,
  }) {
    final day = DateTime(date.year, date.month, date.day);
    if (pollinationDate != null) {
      final p = DateTime(
          pollinationDate.year, pollinationDate.month, pollinationDate.day);
      if (!day.isBefore(p) && day.difference(p).inDays >= harvestAfterDays) {
        return GrowthStage.thuHoach;
      }
    }
    if (seasonStart == null) return null;
    final n = (day.year - seasonStart.year) * 12 +
        (day.month - seasonStart.month) +
        1;
    if (n < 1) return null;
    if (n <= 2) return GrowthStage.phucHoi;
    if (n <= 4) return GrowthStage.tichTru;
    if (n <= 7) return GrowthStage.nuoiBong;
    if (n <= 10) return GrowthStage.nuoiTrai;
    return GrowthStage.vaoCom;
  }
}

/// Loại công việc dùng gần đây nhất (form Thêm ca chỉ hiện sẵn các loại này).
abstract final class RecentWork {
  static const limit = 6;

  /// [shifts]: (ngày, mã loại việc) của các ca. [all]: các mã được phép hiện,
  /// theo thứ tự mặc định; chưa đủ [limit] loại thì lấy thêm từ đầu danh sách.
  static List<String> codes(
      Iterable<(DateTime, List<String>)> shifts, List<String> all) {
    final sorted = shifts.toList()..sort((a, b) => b.$1.compareTo(a.$1));
    final allowed = all.toSet();
    final out = <String>{};
    for (final c in [for (final s in sorted) ...s.$2, ...all]) {
      if (out.length == limit) break;
      if (allowed.contains(c)) out.add(c);
    }
    return out.toList();
  }
}

/// Lọc phân thuốc / vật tư theo loại việc (docs/02 mục 5):
/// Bỏ phân / Tưới phân → chỉ nhóm "Phân bón gốc"; Phun lá / Phun thân cành /
/// Xử lý cây bệnh → chỉ "Thuốc BVTV" + "Phân bón lá". Loại việc khác → không lọc.
abstract final class WorkMaterials {
  static const rootGroups = {'Phân bón gốc'};
  static const sprayGroups = {'Thuốc BVTV', 'Phân bón lá'};

  static const _rootWork = {WorkType.boPhan, WorkType.tuoiPhan};
  static const _sprayWork = {
    WorkType.phunLa,
    WorkType.phunThan,
    WorkType.xuLyBenh,
  };

  /// Tập nhóm được phép; null = không lọc (có loại việc không bị lọc, hoặc
  /// chưa chọn loại việc nào).
  static Set<String>? allowedGroups(Iterable<WorkType> types) {
    final list = types.toList();
    if (list.isEmpty) return null;
    final out = <String>{};
    for (final t in list) {
      if (_rootWork.contains(t)) {
        out.addAll(rootGroups);
      } else if (_sprayWork.contains(t)) {
        out.addAll(sprayGroups);
      } else {
        return null;
      }
    }
    return out;
  }

  static bool allows(Set<String>? allowed, String group) =>
      allowed == null ||
      allowed.any((g) => VnText.fold(g) == VnText.fold(group));
}

/// Một công thức được chọn trong ca kèm số lần pha.
class RecipeUseLines {
  const RecipeUseLines(this.lines, this.times);

  /// (mặt hàng, liều cho 1 lần pha).
  final List<(String itemId, double qty)> lines;
  final int times;
}

/// Phối nhiều công thức trong một ca: vật tư trùng nhau gộp 1 dòng; tính lại
/// từ nguồn mỗi lần đổi số lần pha (không cộng dồn kết quả cũ).
abstract final class RecipeMix {
  /// Kết quả theo thứ tự xuất hiện đầu tiên: công thức trước, dòng thêm tay sau.
  static List<(String itemId, double qty)> merge({
    required List<RecipeUseLines> recipes,
    List<(String itemId, double qty)> manual = const [],
  }) {
    final order = <String>[];
    final sum = <String, double>{};
    void add(String id, double q) {
      if (!sum.containsKey(id)) order.add(id);
      sum[id] = (sum[id] ?? 0) + q;
    }

    for (final r in recipes) {
      for (final (id, q) in r.lines) {
        add(id, q * r.times);
      }
    }
    for (final (id, q) in manual) {
      add(id, q);
    }
    return [
      for (final id in order)
        // Làm tròn 6 số lẻ để 0.1 × 3 không ra 0.30000000000000004.
        (id, (sum[id]! * 1e6).round() / 1e6),
    ];
  }
}
