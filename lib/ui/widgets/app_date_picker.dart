import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import 'app_popups.dart';
import 'glass.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Hộp chọn ngày của app (thay hộp Material): khối nổi có vạch sáng màu nhấn.
/// Trả về null khi đóng mà không chọn.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
  String? confirmText,
}) =>
    showAppDialog<DateTime>(
      context: context,
      builder: (_) => AppDatePickerDialog(
        initialDate: initialDate,
        firstDate: firstDate,
        lastDate: lastDate,
        helpText: helpText,
        confirmText: confirmText,
      ),
    );

class AppDatePickerDialog extends StatefulWidget {
  const AppDatePickerDialog({
    super.key,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.helpText,
    this.confirmText,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? helpText;
  final String? confirmText;

  @override
  State<AppDatePickerDialog> createState() => _AppDatePickerDialogState();
}

class _AppDatePickerDialogState extends State<AppDatePickerDialog> {
  late DateTime _picked = AppCalendar.clampDay(
      widget.initialDate, widget.firstDate, widget.lastDate);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: GlassPanel(
          popup: true,
          lamp: true,
          radius: 34,
          flatColor: scheme.surfaceContainerHigh,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.helpText != null) ...[
                  Text(widget.helpText!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                ],
                AppCalendar(
                  initialDate: _picked,
                  firstDate: widget.firstDate,
                  lastDate: widget.lastDate,
                  onChanged: (d) => _picked = d,
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text('Hủy'.tr),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, _picked),
                      child: Text(widget.confirmText ?? 'Chọn'.tr),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lịch một tháng: ‹ Tháng › ở trên, ngày chọn là chấm tròn màu nhấn. Chạm tên
/// tháng để chọn nhanh tháng / năm; vuốt ngang để đổi tháng.
class AppCalendar extends StatefulWidget {
  const AppCalendar({
    super.key,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.onChanged,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onChanged;

  static DateTime clampDay(DateTime d, DateTime first, DateTime last) {
    final x = _day(d);
    if (x.isBefore(_day(first))) return _day(first);
    if (x.isAfter(_day(last))) return _day(last);
    return x;
  }

  @override
  State<AppCalendar> createState() => _AppCalendarState();
}

class _AppCalendarState extends State<AppCalendar> {
  late DateTime _sel = AppCalendar.clampDay(
      widget.initialDate, widget.firstDate, widget.lastDate);
  late DateTime _month = DateTime(_sel.year, _sel.month);

  /// Đang chọn tháng trong năm (mũi tên đổi năm).
  bool _months = false;

  bool _monthOk(DateTime m) =>
      !DateTime(m.year, m.month + 1, 0).isBefore(_day(widget.firstDate)) &&
      !m.isAfter(_day(widget.lastDate));

  bool _canStep(int d) => _months
      ? (d < 0
          ? _month.year > widget.firstDate.year
          : _month.year < widget.lastDate.year)
      : _monthOk(DateTime(_month.year, _month.month + d));

  void _step(int d) {
    if (!_canStep(d)) return;
    setState(() => _month = _months
        ? DateTime(_month.year + d, _month.month)
        : DateTime(_month.year, _month.month + d));
  }

  void _pick(DateTime d) {
    setState(() {
      _sel = d;
      _month = DateTime(d.year, d.month);
    });
    widget.onChanged(d);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget arrow(IconData i, int d, String tip) => IconButton(
          tooltip: tip,
          onPressed: _canStep(d) ? () => _step(d) : null,
          style: IconButton.styleFrom(
            fixedSize: const Size(40, 40),
            side: BorderSide(color: scheme.onSurface.withValues(alpha: 0.14)),
            shape: const CircleBorder(),
          ),
          icon: Icon(i, size: 22),
        );
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 120) _step(v < 0 ? 1 : -1);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            arrow(Icons.chevron_left_rounded, -1,
                _months ? 'Năm trước'.tr : 'Tháng trước'.tr),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _months = !_months),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _months
                        ? 'Năm {0}'.trf([_month.year])
                        : VnFormat.monthYear(_month),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            arrow(Icons.chevron_right_rounded, 1,
                _months ? 'Năm sau'.tr : 'Tháng sau'.tr),
          ]),
          const SizedBox(height: 10),
          // Cùng chiều cao ở hai chế độ và mọi tháng → khung không nhảy.
          SizedBox(
            height: 28 + 6 * 44,
            child: _months ? _monthGrid(scheme) : _dayGrid(scheme),
          ),
        ],
      ),
    );
  }

  Widget _monthGrid(ColorScheme scheme) => Column(children: [
        for (var r = 0; r < 4; r++)
          Expanded(
            child: Row(children: [
              for (var c = 0; c < 3; c++)
                Expanded(
                  child: Builder(builder: (_) {
                    final m = DateTime(_month.year, r * 3 + c + 1);
                    final on =
                        m.year == _sel.year && m.month == _sel.month;
                    final ok = _monthOk(m);
                    return Padding(
                      padding: const EdgeInsets.all(6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: ok
                            ? () => setState(() {
                                  _month = m;
                                  _months = false;
                                })
                            : null,
                        child: DecoratedBox(
                          decoration: on
                              ? selectedDayDecoration(scheme, circle: false)
                              : const BoxDecoration(),
                          child: Center(
                            child: Text(
                              'Th{0}'.trf([m.month]),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: on
                                    ? scheme.onPrimary
                                    : scheme.onSurface
                                        .withValues(alpha: ok ? 1 : 0.28),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
            ]),
          ),
      ]);

  Widget _dayGrid(ColorScheme scheme) {
    final start = DateTime(
        _month.year, _month.month, 1 - (_month.weekday - DateTime.monday));
    final today = _day(DateTime.now());
    final first = _day(widget.firstDate), last = _day(widget.lastDate);
    return Column(children: [
      SizedBox(
        height: 28,
        child: Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(
                VnFormat.weekdayShort(
                        DateTime(start.year, start.month, start.day + i))
                    .toUpperCase(),
                textAlign: TextAlign.center,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ),
        ]),
      ),
      for (var r = 0; r < 6; r++)
        SizedBox(
          height: 44,
          child: Row(children: [
            for (var c = 0; c < 7; c++)
              Expanded(
                child: Builder(builder: (_) {
                  final d = DateTime(
                      start.year, start.month, start.day + r * 7 + c);
                  final on = d == _sel;
                  final ok = !d.isBefore(first) && !d.isAfter(last);
                  final inMonth = d.month == _month.month;
                  return Center(
                    child: Semantics(
                      selected: on,
                      button: true,
                      label: VnFormat.fullDate(d),
                      excludeSemantics: true,
                      onTap: ok ? () => _pick(d) : null,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: ok ? () => _pick(d) : null,
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: on
                              ? selectedDayDecoration(scheme)
                              : (d == today
                                  ? BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: scheme.primary
                                              .withValues(alpha: 0.7),
                                          width: 1.4),
                                    )
                                  : null),
                          child: Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight:
                                  on ? FontWeight.w800 : FontWeight.w500,
                              color: on
                                  ? scheme.onPrimary
                                  : scheme.onSurface.withValues(
                                      alpha: inMonth && ok ? 1 : 0.28),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
          ]),
        ),
    ]);
  }
}

/// Nền của ngày đang chọn: màu nhấn chuyển sắc và bóng tỏa cùng màu.
BoxDecoration selectedDayDecoration(ColorScheme scheme, {bool circle = true}) =>
    BoxDecoration(
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(18),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(scheme.primary, Colors.white, 0.14)!,
          scheme.primary,
        ],
      ),
      boxShadow: [
        BoxShadow(
          color: scheme.primary.withValues(alpha: 0.42),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
