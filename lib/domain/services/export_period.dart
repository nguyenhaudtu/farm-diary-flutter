import '../../core/i18n/i18n.dart';
import 'day.dart';
import 'money_rules.dart';

/// Các kỳ của bảng Xuất dữ liệu.
enum ExportPeriodKind {
  week('Tuần'),
  month('Tháng'),
  year('Năm'),
  season('Vụ'),
  all('Tất cả'),
  custom('Tùy chỉnh');

  const ExportPeriodKind(this._label);
  final String _label;
  String get label => _label.tr;

  /// Lùi / tiến kỳ được bằng nút mũi tên.
  bool get steps => this != all && this != custom;
}

/// Kỳ xuất: loại kỳ + số kỳ đã lùi ([back] = 0: tuần / tháng / năm này, vụ mới
/// nhất) hoặc khoảng ngày tự chọn.
class ExportPeriod {
  const ExportPeriod(this.kind, {this.back = 0, this.from, this.to});

  final ExportPeriodKind kind;
  final int back;
  final DateTime? from;
  final DateTime? to;

  MoneySeason? season(List<MoneySeason> seasons) =>
      kind != ExportPeriodKind.season || seasons.isEmpty
          ? null
          : seasons[back.clamp(0, seasons.length - 1)];

  /// Còn kỳ cũ hơn để lùi không (vụ: hết danh sách thì thôi).
  bool canGoBack(List<MoneySeason> seasons) =>
      kind.steps &&
      (kind != ExportPeriodKind.season || back + 1 < seasons.length);

  DateSpan span(DateTime now, List<MoneySeason> seasons) =>
      _span(now, seasons, back);

  /// Kỳ liền trước để so sánh; Tùy chỉnh: cùng số ngày ngay trước đó.
  DateSpan? previous(DateTime now, List<MoneySeason> seasons) {
    switch (kind) {
      case ExportPeriodKind.all:
        return null;
      case ExportPeriodKind.season:
        return back + 1 < seasons.length ? _span(now, seasons, back + 1) : null;
      case ExportPeriodKind.custom:
        final s = span(now, seasons);
        final days = Day.diff(s.from, s.to) + 1;
        return DateSpan(Day.add(s.from, -days), Day.add(s.from, -1), '');
      case ExportPeriodKind.week ||
            ExportPeriodKind.month ||
            ExportPeriodKind.year:
        return _span(now, seasons, back + 1);
    }
  }

  DateSpan _span(DateTime now, List<MoneySeason> seasons, int back) {
    switch (kind) {
      case ExportPeriodKind.week:
        return MoneyPeriod.resolve(
            kind: MoneyPeriodKind.week,
            now: now,
            from: Day.add(
                MoneyPeriod.defaultFrom(MoneyPeriodKind.week, now), -7 * back));
      case ExportPeriodKind.month:
        return MoneyPeriod.resolve(
            kind: MoneyPeriodKind.month,
            now: now,
            from: DateTime(now.year, now.month - back));
      case ExportPeriodKind.year:
        return MoneyPeriod.resolve(
            kind: MoneyPeriodKind.year, now: DateTime(now.year - back));
      case ExportPeriodKind.season:
        return MoneyPeriod.resolve(
            kind: MoneyPeriodKind.season,
            now: now,
            seasons: seasons,
            season: back);
      case ExportPeriodKind.all:
        return MoneyPeriod.resolve(kind: MoneyPeriodKind.all, now: now);
      case ExportPeriodKind.custom:
        final a = Day.of(from ?? DateTime(now.year, now.month));
        final b = Day.of(to ?? now);
        return b.isBefore(a) ? DateSpan(b, a, '') : DateSpan(a, b, '');
    }
  }
}
