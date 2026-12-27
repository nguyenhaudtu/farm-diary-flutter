import '../services/shift_weather.dart';
import '../../core/i18n/i18n.dart';

/// Trạng thái ca làm — giữ đúng nghiệp vụ bản PWA.
enum ShiftStatus {
  /// Chưa làm: ca dự kiến, CHƯA trừ kho.
  planned('Chưa làm'),

  /// Đang làm: đã trừ kho.
  inProgress('Đang làm'),

  /// Đã làm: đã trừ kho.
  done('Đã làm'),

  /// Kết thúc sớm (ca trong chuỗi dừng trước hạn): đã trừ kho, các ca chưa
  /// làm phía sau trong chuỗi bị bỏ.
  endedEarly('Kết thúc sớm');

  const ShiftStatus(this._label);
  final String _label;
  String get label => _label.tr;

  /// Còn nhắc `ke_hoach` đang chờ (Chưa làm / Đang làm).
  bool get isPending =>
      this == ShiftStatus.planned || this == ShiftStatus.inProgress;

  /// Trạng thái kế tiếp khi bấm nhãn trên ô ca: Chưa làm → Đang làm → Đã làm
  /// → Chưa làm. Kết thúc sớm coi như đã làm.
  ShiftStatus get next => switch (this) {
        ShiftStatus.planned => ShiftStatus.inProgress,
        ShiftStatus.inProgress => ShiftStatus.done,
        ShiftStatus.done || ShiftStatus.endedEarly => ShiftStatus.planned,
      };

  /// Thứ tự hiển thị trong ngày: Đang làm → Chưa làm → Đã làm → Kết thúc sớm.
  int get sortOrder => switch (this) {
        ShiftStatus.inProgress => 0,
        ShiftStatus.planned => 1,
        ShiftStatus.done => 2,
        ShiftStatus.endedEarly => 3,
      };
}

/// Chuỗi ca dài ngày (`shifts.ser` = {id, i, n, useLeft, more}).
/// Mỗi ca trong chuỗi là MỘT ngày; [id] = id ca đầu tiên.
class ShiftSeries {
  const ShiftSeries({
    required this.id,
    required this.i,
    required this.n,
    this.useLeft = false,
    this.more = true,
  });

  final String id;

  /// Thứ tự ca trong chuỗi (1…n).
  final int i;

  /// Số ngày của chuỗi.
  final int n;

  /// Ca thứ 2+: "Dùng phân thuốc còn lại của ca trước".
  final bool useLeft;

  /// Ca thứ 2+: "Pha thêm (như ca trước)".
  final bool more;

  static ShiftSeries? fromJson(Map<String, Object?>? m) {
    if (m == null || m['id'] == null) return null;
    int toInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 1;
    return ShiftSeries(
      id: '${m['id']}',
      i: toInt(m['i']),
      n: toInt(m['n']),
      useLeft: m['useLeft'] == true,
      more: m['more'] != false,
    );
  }

  Map<String, Object?> toJson() =>
      {'id': id, 'i': i, 'n': n, 'useLeft': useLeft, 'more': more};

  ShiftSeries copyWith({int? i, int? n, bool? useLeft, bool? more}) =>
      ShiftSeries(
        id: id,
        i: i ?? this.i,
        n: n ?? this.n,
        useLeft: useLeft ?? this.useLeft,
        more: more ?? this.more,
      );

  bool get isChain => n > 1;
  bool get isLast => i >= n;

  /// Trừ kho được không: ca thứ 2+ chỉ dùng phần còn lại mà KHÔNG pha thêm
  /// → không trừ kho (`dedOn` bản PWA).
  bool get deductsStock => !(i > 1 && useLeft && !more);

  /// " (5 ngày - ca thứ 2)" như bản PWA.
  String get tag {
    if (!isChain) return '';
    final ord = i == 1
        ? 'ca đầu tiên'.tr
        : i == n
            ? 'ca cuối cùng'.tr
            : 'ca thứ {0}'.trf([i]);
    return ' ({0} ngày - {1})'.trf([n, ord]);
  }
}

/// Ca làm cho giao diện.
class Shift {
  const Shift({
    required this.id,
    required this.name,
    required this.date,
    required this.status,
    required this.workType,
    required this.plot,
    this.series,
    this.laborCost = 0,
    this.materialCost = 0,
    this.workCodes = const [],
    this.waterMin,
    this.weather,
    this.rainMm,
  });

  final String id;
  final String name;
  final DateTime date;
  final ShiftStatus status;
  final String workType;
  final String plot;

  /// Mã loại việc (`WorkType.code`, đã chuẩn hóa mã cũ).
  final List<String> workCodes;

  /// Số phút tưới (loại việc Tưới).
  final int? waterMin;

  /// Thời tiết ghi tay (trống = theo Open-Meteo) và lượng mưa ngày đó (mm).
  final String? weather;
  final double? rainMm;
  final ShiftSeries? series;
  final int laborCost;
  final int materialCost;

  int get totalCost => laborCost + materialCost;
  bool get isChain => series?.isChain ?? false;

  /// Tên kèm vị trí trong chuỗi, vd "Tưới 40p (4 ngày - ca thứ 2)".
  /// Thời tiết hiển thị cạnh tên ca: chỉ khi có mưa (Mưa / Giông bão).
  ShiftWeather? get rainTag {
    final w = ShiftWeather.effective(weather, rainMm);
    return w != null && w.isRain ? w : null;
  }

  String get displayName => name + (series?.tag ?? '');
}
