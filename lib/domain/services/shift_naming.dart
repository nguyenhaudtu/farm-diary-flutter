import '../models/farm_enums.dart';
import '../../core/i18n/i18n.dart';

/// Tên ca tự đặt — giống `autoTitle` bản PWA: Loại việc + tên phân thuốc /
/// vật tư (gắn vào loại việc "chủ" đầu tiên), hoặc số phút tưới.
/// VD: "Phun lá Lazio Teen CC500EC", "Tưới 20p", "Bỏ Kali", "Bỏ phân nở".
abstract final class ShiftNaming {
  static const _short = {WorkType.boPhan: 'Bỏ', WorkType.tuoiPhan: 'Tưới'};

  /// Loại việc có thể "mang" tên vật tư.
  static const _itemHost = [
    WorkType.phunLa,
    WorkType.phunThan,
    WorkType.xuLyBenh,
    WorkType.boPhan,
    WorkType.tuoiPhan,
    WorkType.suaChua,
    WorkType.cotCanh,
    WorkType.cotTrai,
  ];

  static final _phanPrefix = RegExp(r'^phân\s', caseSensitive: false);

  static String autoName({
    required List<WorkType> workTypes,
    List<String> extraLabels = const [],
    int? waterMin,
    List<String> materialNames = const [],
  }) {
    if (workTypes.isEmpty && extraLabels.isEmpty) return 'Ca làm việc'.tr;
    final host = materialNames.isEmpty
        ? null
        : _itemHost.where(workTypes.contains).firstOrNull;
    return workTypes.map((k) {
      String t;
      if (k == host) {
        final short = _short[k]?.tr;
        final names = short == null
            ? materialNames
            : [
                for (final n in materialNames)
                  _phanPrefix.hasMatch(n) ? 'p${n.substring(1)}' : n,
              ];
        t = '${short ?? k.display} ${names.join(' ')}';
      } else {
        t = k.display;
      }
      if (k == WorkType.tuoi && waterMin != null && waterMin > 0) {
        t += ' ${waterMin}p';
      }
      return t;
    }).followedBy(extraLabels).join(' + ');
  }
}
