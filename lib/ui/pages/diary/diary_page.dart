import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/vn_format.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/shift.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../domain/services/day.dart';
import '../../../state/diary_range.dart';
import '../../../state/money_period.dart';
import '../stats/stat_lists.dart';
import '../../../state/diary_view.dart';
import '../../../state/navigation/app_tab.dart';
import '../../details/master_detail.dart';
import '../../details/day_detail.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../state/layout/dash_layout.dart';
import '../../../state/settings/view_memory.dart';
import '../../forms/shift_actions.dart';
import '../../shell/day_reminder.dart';
import '../../widgets/remembered_sub_tab.dart';
import '../../widgets/animated_indexed_stack.dart';
import '../../../state/navigation/detail_state.dart';
import '../../widgets/dash_grid.dart';
import '../../widgets/share_pie.dart';
import '../today/today_tiny_tiles.dart' show TinyCard;
import '../../widgets/common.dart';
import '../../widgets/auto_hide_bar.dart';
import '../../widgets/float_button.dart';
import '../../widgets/function_strip.dart' show StripAction;
import '../../widgets/pill_segmented.dart';
import '../../widgets/shift_tile.dart';
import '../../widgets/tap_twice.dart';
import '../../widgets/water_reminder_tile.dart';
import '../../../state/today_data.dart';
import '../../../domain/services/money_rules.dart' show MoneyPeriod, MoneyPeriodKind;
import '../../../state/settings/app_settings.dart';
import '../money/period_bar.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/glass.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/choice.dart';

/// Nhật ký: Tuần / Tháng / Ca làm (Thống kê việc nằm ở tab Thống kê).
class DiaryPage extends ConsumerStatefulWidget {
  const DiaryPage({super.key});

  @override
  ConsumerState<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends ConsumerState<DiaryPage>
    with RememberedSubTab {
  @override
  String get subTabKey => ViewMemory.diaryMode;
  @override
  int get subTabCount => 3;
  @override
  AppTab get subTabOwner => AppTab.diary;

  @override
  Widget build(BuildContext context) {
    return MasterDetail(
      tab: AppTab.diary,
      // Như các trang khác: khung phải chỉ mở khi chạm một ô (Tháng: khi đã chọn ngày).
      forceShow: subTab == 1 && ref.watch(diarySelectedDayProvider) != null,
      emptyText: 'Chọn một ca để xem chi tiết và đổi trạng thái.'.tr,
      emptyIcon: Icons.event_note_outlined,
      // Tháng: ca làm trong ngày là ô riêng nằm trên chi tiết ca.
      topPane: subTab == 1 ? const DayShiftsPane() : null,
      topPaneHeight: dayShiftsPaneHeight([
        for (final s in ref.watch(shiftsProvider))
          if (Day.same(s.date, ref.watch(diarySelectedDayProvider) ?? DateTime.now())) s,
      ].length),
      master: _master(),
    );
  }

  /// Màn lớn đặt dọc (cột icon): nút của Tuần, Ca làm (kỳ + lọc trạng thái).
  List<StripAction>? _filterActions() {
    if (context.floatTools) return null;
    if (subTab == 0 && _weekWide(context)) return _weekTools(context, ref);
    if (subTab != 2) return null;
    final statuses = ref.watch(shiftStatusFilterProvider);
    return [
      ...periodStripActions(context, ref, shifts: true),
      const StripAction.divider(),
      for (final st in _statusOrder)
        StripAction(
          statuses.contains(st) ? Icons.check_circle : Icons.circle_outlined,
          st.label,
          () => ref.read(shiftStatusFilterProvider.notifier).toggle(st),
          on: statuses.contains(st),
          color: _filterColor(context, st),
        ),
    ];
  }

  final _tap = TapTwice();

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }

  /// Ô Tuần / Tháng / Ca làm: bấm 1 lần sang mục đó (đang chọn thì mở chọn ngày
  /// đầu); bấm nhanh 2 lần vào Tuần / Tháng thì về tuần này / tháng này.
  void _tapMode(int i) {
    final again = i == subTab;
    if (!again) setSubTab(i);
    if (i > 1) return;
    _tap.tap(i, twice: () => _goNow(i), once: again ? () => _reselect(i) : null);
  }

  void _goNow(int i) => i == 0
      ? ref.read(diaryWeekProvider.notifier).today()
      : ref.read(diaryMonthProvider.notifier).today();

  /// Bấm lại Tuần / Tháng đang chọn: chọn ngày đầu (7 ngày / 1 tháng).
  Future<void> _reselect(int i) async {
    if (!mounted) return;
    if (i == 0) {
      final d = await pickPeriodStart(
          context, MoneyPeriodKind.week, ref.read(diaryWeekProvider).start);
      if (d != null) ref.read(diaryWeekProvider.notifier).pick(d);
    } else if (i == 1) {
      final d = await pickPeriodStart(
          context, MoneyPeriodKind.month, ref.read(diaryMonthProvider));
      if (d != null) ref.read(diaryMonthProvider.notifier).pick(d);
    }
  }

  Widget _master() {
    final float = context.floatTools;
    final Widget? tools = switch (subTab) {
      0 when _weekWide(context) => const _WeekToolsBar(),
      2 => const _ShiftFilter(),
      _ => null,
    };
    return FunctionBarLayout(
      filterActions: _filterActions(),
      filter: float ? null : tools,
      barActions: [
        for (final (i, l) in ['Tuần', 'Tháng', 'Ca làm'].indexed)
          StripAction(
            const [
              Icons.view_week_outlined,
              Icons.calendar_month_outlined,
              Icons.event_note_outlined,
            ][i],
            l.tr,
            () => _tapMode(i),
            on: i == subTab,
          ),
      ],
      bar: PillSegmented(
        labels: ['Tuần'.tr, 'Tháng'.tr, 'Ca làm'.tr],
        index: subTab,
        onChanged: _tapMode,
        onReselect: _tapMode,
      ),
      child: FloatArea(
        page: subTab,
        bar: float ? tools : null,
        child: AnimatedIndexedStack(
          index: subTab,
          children: const [
            _WeekView(),
            _MonthView(),
            _ShiftListView(),
          ],
        ),
      ),
    );
  }
}
/// Vuốt ngang trên khối lịch → tuần/tháng kế bên (không kéo theo cả trang).
/// [onStep]: +1 = kế tiếp (vuốt sang trái), -1 = trước đó.
class _SwipeStep extends StatelessWidget {
  const _SwipeStep({required this.onStep, required this.child});

  final ValueChanged<int> onStep;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 250) return;
          onStep(v < 0 ? 1 : -1);
        },
        child: child,
      );
}

// ---------------------------------------------------------------- Tuần
/// Màn lớn (trừ điện thoại xoay ngang): Tuần xếp ngày theo cột dọc bên trái.
bool _weekWide(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return Breakpoints.isWide(size) && !Breakpoints.isDual(size);
}

/// 3 nút của Tuần: cập nhật ca hôm nay, đổi chiều, ẩn ngày không có ca.
List<StripAction> _weekTools(BuildContext context, WidgetRef ref) {
  final wk = ref.watch(diaryWeekProvider);
  final ctrl = ref.read(diaryWeekProvider.notifier);
  return [
    StripAction(Icons.notifications_active_outlined, 'Cập nhật ca hôm nay'.tr,
        () => showDayReminder(context)),
    StripAction(
        Icons.swap_vert_rounded,
        wk.reversed
            ? 'Đang CN→T2 (bấm đổi T2→CN)'.tr
            : 'Đang T2→CN (bấm đổi CN→T2)'.tr,
        ctrl.toggleReversed,
        on: wk.reversed),
    StripAction(
        wk.hideEmpty
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined,
        wk.hideEmpty
            ? 'Hiện ngày không có ca'.tr
            : 'Ẩn ngày không có ca'.tr,
        ctrl.toggleHideEmpty,
        on: wk.hideEmpty),
  ];
}

/// Màn lớn: 3 nút của Tuần. Đặt ngang: nút nổi; đặt dọc: một hàng trong thanh
/// chức năng.
class _WeekToolsBar extends ConsumerWidget {
  const _WeekToolsBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tools = _weekTools(context, ref);
    if (context.floatTools) {
      return FloatRow(children: [
        for (final t in tools)
          FloatButton(icon: t.icon!, tooltip: t.tip, onTap: t.onTap, on: t.on),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Center(
        heightFactor: 1,
        child: GlassPill(
          halo: false,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final t in tools)
              IconButton(
                tooltip: t.tip,
                isSelected: t.on,
                onPressed: t.onTap,
                icon: Icon(t.icon),
              ),
          ]),
        ),
      ),
    );
  }
}

class _WeekView extends ConsumerStatefulWidget {
  const _WeekView();

  @override
  ConsumerState<_WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends ConsumerState<_WeekView> {
  @override
  Widget build(BuildContext context) {
    final shifts = ref.watch(shiftsProvider);
    final wk = ref.watch(diaryWeekProvider);
    final week = wk.start;
    final byDay = <DateTime, List<Shift>>{};
    for (final s in shifts) {
      (byDay[DateTime(s.date.year, s.date.month, s.date.day)] ??= []).add(s);
    }
    var days = [
      for (var i = 0; i < 7; i++)
        DateTime(week.year, week.month, week.day + i),
    ];
    if (wk.reversed) days = days.reversed.toList();
    if (wk.hideEmpty) {
      days = [for (final d in days) if ((byDay[d] ?? const []).isNotEmpty) d];
    }

    if (_weekWide(context)) return _WeekAgenda(days: days, byDay: byDay);
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1000 ? 3 : (c.maxWidth >= 640 ? 2 : 1);
      const gap = 10.0;
      const side = 16.0;
      return ListView(
        primary: false,
        padding: EdgeInsets.only(top: 4, bottom: 8 + MediaQuery.paddingOf(context).bottom),
        children: [
          const _WeekHeader(),
          _SwipeStep(
            onStep: ref.read(diaryWeekProvider.notifier).move,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: side),
              child: days.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: Text('Tuần này chưa có ca nào.'.tr)),
                    )
                  : _DayMasonry(
                      cols: cols,
                      gap: gap,
                      days: days,
                      byDay: byDay,
                    ),
            ),
          ),
        ],
      );
    });
  }
}

/// Khoảng chừa dưới để đáy nội dung ngang đáy thanh điều hướng (cột icon);
/// thanh chức năng nằm ngang ở đáy thì dừng ngay trên thanh đó.
double _railBottom(BuildContext context, WidgetRef ref) =>
    MediaQuery.paddingOf(context).bottom +
    (functionStripShown(context, ref) ? 18 : 8);

/// Tuần trên màn lớn: cột trái là các ngày xếp dọc, bên phải là ca của ngày đó.
class _WeekAgenda extends ConsumerWidget {
  const _WeekAgenda({required this.days, required this.byDay});

  final List<DateTime> days;
  final Map<DateTime, List<Shift>> byDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const gap = 8.0;
    return Column(children: [
      const SizedBox(height: 4),
      const _WeekHeader(),
      Expanded(
        child: _SwipeStep(
          onStep: ref.read(diaryWeekProvider.notifier).move,
          child: days.isEmpty
              ? Center(child: Text('Tuần này chưa có ca nào.'.tr))
              : LayoutBuilder(builder: (context, c) {
                  final bottom = _railBottom(context, ref);
                  // Đủ 7 ngày thì chia đều cho kín tới đáy thanh điều hướng.
                  final minH =
                      (c.maxHeight - bottom - gap * (days.length - 1)) / 7;
                  return ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(16, 0, 16, bottom),
                    children: [
                      for (final (i, d) in days.indexed) ...[
                        if (i > 0) const SizedBox(height: gap),
                        ConstrainedBox(
                          constraints:
                              BoxConstraints(minHeight: minH.clamp(64.0, 160.0)),
                          child: _AgendaDay(
                              day: d, shifts: byDay[d] ?? const <Shift>[]),
                        ),
                      ],
                    ],
                  );
                }),
        ),
      ),
    ]);
  }
}

class _AgendaDay extends ConsumerWidget {
  const _AgendaDay({required this.day, required this.shifts});

  final DateTime day;
  final List<Shift> shifts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isToday = Day.same(day, DateTime.now());
    final done = shifts
        .where((s) =>
            s.status == ShiftStatus.done || s.status == ShiftStatus.endedEarly)
        .length;
    final accent =
        day.weekday == DateTime.sunday ? scheme.error : scheme.primary;
    final muted =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Card(
      margin: EdgeInsets.zero,
      shape: isToday
          ? outlinedCardShape(context)
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Row(children: [
          SizedBox(
            width: 92,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isToday ? 'Hôm nay'.tr : VnFormat.weekdayShort(day),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15, color: accent),
                ),
                Text(
                  isToday
                      ? '${VnFormat.weekdayShort(day)} ${VnFormat.dayMonth(day)}'
                      : VnFormat.dayMonth(day),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted,
                ),
                if (shifts.isNotEmpty)
                  Text('{0} ca'.trf(['$done/${shifts.length}']),
                      maxLines: 1, style: muted),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: shifts.isEmpty
                ? Text('Không có ca.'.tr, style: muted)
                : LayoutBuilder(builder: (context, c) {
                    final cols = (c.maxWidth / 280).floor().clamp(1, 4);
                    final w = (c.maxWidth - 8 * (cols - 1)) / cols;
                    return Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final s in shifts)
                        SizedBox(
                          width: w,
                          height: 56,
                          child: ShiftTile(
                              shift: s, showDate: false, compact: true),
                        ),
                    ]);
                  }),
          ),
          IconButton(
            tooltip: 'Thêm ca ngày {0}'.trf([VnFormat.dayMonth(day)]),
            visualDensity: VisualDensity.compact,
            onPressed: () => addShift(context, ref, date: day),
            icon: const Icon(Icons.add_rounded),
          ),
        ]),
      ),
    );
  }
}

/// Các thẻ ngày xếp liền kề theo cột (thẻ cao / thấp không để lại khoảng trống).
class _DayMasonry extends StatelessWidget {
  const _DayMasonry({
    required this.cols,
    required this.gap,
    required this.days,
    required this.byDay,
  });

  final int cols;
  final double gap;
  final List<DateTime> days;
  final Map<DateTime, List<Shift>> byDay;

  @override
  Widget build(BuildContext context) {
    // Ước lượng chiều cao thẻ rồi đặt vào cột đang thấp nhất.
    final heights = List<double>.filled(cols, 0);
    final columns = List.generate(cols, (_) => <Widget>[]);
    for (final d in days) {
      final list = byDay[d] ?? const <Shift>[];
      final h = 56 + (list.isEmpty ? 24 : list.length * 82);
      var best = 0;
      for (var i = 1; i < cols; i++) {
        if (heights[i] < heights[best]) best = i;
      }
      columns[best].add(Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: _DayCard(day: d, shifts: list),
      ));
      heights[best] += h + gap;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cols; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: Column(children: columns[i])),
        ],
      ],
    );
  }
}

/// Đầu trang Tuần: khoảng ngày + số ca (bấm để chọn ngày đầu, bấm 2 lần về
/// tuần này).
/// Đổi tuần: vuốt ngang hoặc bấm lại Tuần.
class _WeekHeader extends ConsumerWidget {
  const _WeekHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shifts = ref.watch(shiftsProvider);
    final wk = ref.watch(diaryWeekProvider);
    final ctrl = ref.read(diaryWeekProvider.notifier);
    final theme = Theme.of(context);
    final week = wk.start;
    final end = DateTime(week.year, week.month, week.day + 6);
    final isThisWeek = week == VnFormat.startOfWeek(DateTime.now());
    final weekShifts = [
      for (final s in shifts)
        if (!Day.of(s.date).isBefore(week) && !Day.of(s.date).isAfter(end)) s,
    ];
    final doneCount = weekShifts
        .where((s) =>
            s.status == ShiftStatus.done || s.status == ShiftStatus.endedEarly)
        .length;
    IconButton small(String tip, IconData icon, VoidCallback onTap,
            {bool on = false}) =>
        IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 32, height: 40),
          padding: EdgeInsets.zero,
          iconSize: 20,
          isSelected: on,
          onPressed: onTap,
          icon: Icon(icon),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, _weekWide(context) ? 16 : 8, 8),
      child: Row(
        children: [
          // Khoảng ngày + số ca; bấm để chọn ngày đầu (xem 7 ngày).
          Expanded(
            child: ChoiceTray(
              child: ChoicePlate(
              selected: true,
              onTap: () async {
                final d = await pickPeriodStart(
                    context, MoneyPeriodKind.week, week);
                if (d != null) ctrl.pick(d);
              },
              onDoubleTap: ctrl.today,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${VnFormat.dayMonth(week)}–${VnFormat.dayMonth(end)}',
                        maxLines: 1,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isThisWeek
                            ? 'Tuần này · đã làm {0} / {1} ca'.trf([doneCount, weekShifts.length])
                            : 'Đã làm {0} / {1} ca'.trf([doneCount, weekShifts.length]),
                        maxLines: 1,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: ChoiceStyle.of(context).ink(true)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          ),
          // Màn lớn: 3 nút này là nút nổi hoặc nằm trên thanh chức năng.
          if (!_weekWide(context))
            for (final t in _weekTools(context, ref))
              small(t.tip, t.icon!, t.onTap!, on: t.on),
        ],
      ),
    );
  }
}class _DayCard extends ConsumerWidget {
  const _DayCard({required this.day, required this.shifts});

  final DateTime day;
  final List<Shift> shifts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final isToday = day == DateTime(now.year, now.month, now.day);
    final done = shifts
        .where((s) =>
            s.status == ShiftStatus.done || s.status == ShiftStatus.endedEarly)
        .length;
    final accent = day.weekday == DateTime.sunday ? scheme.error : scheme.primary;
    return Card(
      shape: isToday
          ? outlinedCardShape(context)
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${isToday ? 'Hôm nay · ' : ''}'
                    '${VnFormat.weekdayShort(day)} ${VnFormat.dayMonth(day)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: accent),
                  ),
                ),
                if (shifts.isNotEmpty)
                  Text('$done/${shifts.length} ca',
                      maxLines: 1,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                IconButton(
                  tooltip: 'Thêm ca ngày {0}'.trf([VnFormat.dayMonth(day)]),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => addShift(context, ref, date: day),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            if (shifts.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Text('Không có ca.'.tr,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              )
            else
              for (final s in shifts)
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 4),
                  child: ShiftTile(shift: s, showDate: false),
                ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Tháng
class _MonthView extends ConsumerStatefulWidget {
  const _MonthView();

  @override
  ConsumerState<_MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends ConsumerState<_MonthView> {
  late DateTime _selected = _today;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  void _select(DateTime d) {
    // Đổi ngày: đóng chi tiết của ngày cũ để danh sách và chi tiết khớp nhau.
    if (!Day.same(d, _selected)) {
      ref.read(openDetailsProvider.notifier).close(AppTab.diary);
    }
    setState(() => _selected = d);
    // Form Thêm ca lấy ngày đang xem làm ngày mặc định.
    ref.read(diarySelectedDayProvider.notifier).select(d);
  }

  @override
  Widget build(BuildContext context) {
    final shifts = ref.watch(shiftsProvider);
    final month = ref.watch(diaryMonthProvider);
    final byDay = <DateTime, List<Shift>>{};
    for (final s in shifts) {
      // Mỗi ca = 1 ngày (ca dài ngày là chuỗi ca từng ngày).
      (byDay[DateTime(s.date.year, s.date.month, s.date.day)] ??= []).add(s);
    }
    final daySelected = byDay[_selected] ?? const <Shift>[];

    // [cellH]: chiều cao một ô ngày (màn lớn kéo lịch xuống ngang đáy thanh
    // điều hướng); null = theo cỡ mặc định.
    Widget calendar([double? cellH]) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _MonthHeader(),
        _SwipeStep(
          onStep: ref.read(diaryMonthProvider.notifier).move,
          child: GlassPanel(
            lamp: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
              child: _MonthGrid(
            from: month,
            to: MoneyPeriod.monthEnd(month),
            selected: _selected,
            byDay: byDay,
            onSelect: _select,
            cellHeight: cellH,
              ),
            ),
          ),
        ),
      ],
    );
    final dayList = [
      GroupHeader(
        'Ca làm trong ngày ({0})'.trf([daySelected.length]),
        trailing: VnFormat.fullDate(_selected),
      ),
      if (daySelected.isEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('Không có ca nào.'.tr),
        ),
      for (final s in daySelected)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: ShiftTile(shift: s, showDate: false),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => addShift(context, ref, date: _selected),
          icon: const Icon(Icons.add_rounded),
          label: Text('Thêm ca ngày {0}'.trf([VnFormat.dayMonth(_selected)])),
        ),
      ),
    ];

    return LayoutBuilder(builder: (context, c) {
      // Màn chia khung: chỉ hiện lịch, ca trong ngày ở khung phải.
      if (Breakpoints.isSplit(MediaQuery.sizeOf(context))) {
        final bottom = _railBottom(context, ref);
        // Trừ đầu trang (_monthHeadH), viền lịch và hàng Thứ.
        final cell =
            (c.maxHeight - 4 - bottom - _monthHeadH - _monthFrameH) / 6;
        return ListView(
          primary: false,
          padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
          children: [calendar(cell < 54 ? 54 : cell)],
        );
      }
      // Màn rộng vừa: lịch trái (hiện tên ca), danh sách ngày phải.
      if (c.maxWidth >= 900) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: ListView(
                primary: false,
                padding: EdgeInsets.fromLTRB(16, 4, 8, 8 + MediaQuery.paddingOf(context).bottom),
                children: [calendar()],
              ),
            ),
            Expanded(
              flex: 2,
              child: ListView(
                primary: false,
                padding: EdgeInsets.fromLTRB(8, 0, 16, 8 + MediaQuery.paddingOf(context).bottom),
                children: dayList,
              ),
            ),
          ],
        );
      }
      // Cuộn như mọi trang (luôn kéo được, kể cả khi vừa màn hình): trước đây
      // khóa cuộn khi nội dung vừa khít → thanh ẩn rồi không vuốt lại được.
      return ListView(
        primary: false,
        padding: EdgeInsets.fromLTRB(16, 4, 16, 8 + MediaQuery.paddingOf(context).bottom),
        children: [calendar(), ...dayList],
      );
    });
  }
}

/// Cao của đầu trang Tháng, và phần khung lịch ngoài 6 hàng ngày.
const double _monthHeadH = 52;
const double _monthFrameH = 14 + 8 + 18 + 4;

/// Đầu trang Tháng: khoảng đang xem (bấm để chọn ngày đầu) + về tháng này.
/// Đổi tháng: vuốt ngang trên lịch hoặc bấm lại Tháng.
class _MonthHeader extends ConsumerWidget {
  const _MonthHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = ref.watch(diaryMonthProvider);
    final ctrl = ref.read(diaryMonthProvider.notifier);
    final to = MoneyPeriod.monthEnd(from);
    return Container(
      height: _monthHeadH,
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: ChoiceTray(
              child: ChoicePlate(
                selected: true,
                onTap: () async {
                  final d = await pickPeriodStart(
                      context, MoneyPeriodKind.month, from);
                  if (d != null) ctrl.pick(d);
                },
                onDoubleTap: ctrl.today,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        from.day == 1
                            ? VnFormat.monthYear(from)
                            : '${VnFormat.dayMonth(from)} – ${VnFormat.dateShort(to)}',
                        maxLines: 1,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lịch 6 hàng từ thứ Hai của tuần chứa [from]; ngày trong [from]..[to] đậm.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.from,
    required this.to,
    required this.selected,
    required this.byDay,
    required this.onSelect,
    this.cellHeight,
  });

  final double? cellHeight;
  final DateTime from;
  final DateTime to;
  final DateTime selected;
  final Map<DateTime, List<Shift>> byDay;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = VnFormat.startOfWeek(from);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

    return Column(
      children: [
        // Hàng Thứ chữ nhạt như lịch chọn ngày, CN chữ đỏ.
        SizedBox(
          height: 18,
          child: Row(
            children: [
              for (final w in weekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: w == 'CN'
                            ? scheme.error.withValues(alpha: 0.8)
                            : scheme.onSurfaceVariant.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                ),
            ],
        ),
        ),
        const SizedBox(height: 4),
        // Lịch cố định 6 hàng (42 ô).
        for (var row = 0; row < 6; row++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Builder(builder: (context) {
                  final d = DateTime(
                      first.year, first.month, first.day + row * 7 + col);
                  return Expanded(
                    child: _DayCell(
                      day: d,
                      inMonth: !d.isBefore(from) && !d.isAfter(to),
                      today: today,
                      selected: selected,
                      shifts: byDay[d] ?? const [],
                      onTap: onSelect,
                      height: cellHeight,
                    ),
                  );
                }),
            ],
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.today,
    required this.selected,
    required this.shifts,
    required this.onTap,
    this.height,
  });

  /// Chiều cao cả ô (gồm lề); null = theo cỡ mặc định.
  final double? height;
  final DateTime day;
  final bool inMonth;
  final DateTime today;
  final DateTime selected;
  final List<Shift> shifts;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isSel = day == selected;
    final isToday = day == today;
    final dim = scheme.onSurfaceVariant.withValues(alpha: 0.5);
    final numColor = isToday
        ? scheme.primary
        : (!inMonth
            ? dim
            : (day.weekday == DateTime.sunday
                ? scheme.error
                : scheme.onSurface));
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onTap(day),
          child: LayoutBuilder(builder: (context, c) {
            // Màn rộng (ô đủ rộng): hiện tên ca; điện thoại: chấm 6 px.
            final h = height == null
                ? (c.maxWidth >= 76 ? 92.0 : 50.0)
                : height! - 4;
            final names = c.maxWidth >= 76 && h >= 72;
            // Số dòng tên ca vừa trong ô (chừa một dòng cho "+n ca").
            final room = ((h - 6 - 28) / 17).floor();
            final lines = shifts.length <= room
                ? shifts.length
                : (room - 1).clamp(1, shifts.length);
            return SizedBox(
              height: h,
              child: Padding(
                padding: EdgeInsets.fromLTRB(names ? 6 : 0, 4, names ? 6 : 0, 2),
                child: Column(
                  mainAxisAlignment:
                      names ? MainAxisAlignment.start : MainAxisAlignment.center,
                  crossAxisAlignment: names
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: isSel
                          ? selectedDayDecoration(scheme)
                          : (isToday
                              ? BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: scheme.primary
                                          .withValues(alpha: 0.7),
                                      width: 1.4),
                                )
                              : null),
                      child: Text(
                        '${day.day}',
                        style: TextStyle(
                          fontWeight:
                              isToday || isSel ? FontWeight.w800 : FontWeight.w500,
                          color: isSel ? scheme.onPrimary : numColor,
                        ),
                      ),
                    ),
                    if (names) ...[
                      for (final s in shifts.take(lines))
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: s.status.color(context),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      color: inMonth
                                          ? scheme.onSurface
                                          : dim),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (shifts.length > lines)
                        Text('+${shifts.length - lines} ca',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary)),
                    ] else ...[
                      const SizedBox(height: 4),
                      // Chừa chỗ chấm cả khi không có ca → số ngày thẳng hàng.
                      SizedBox(
                        height: 6,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final s in shifts.take(3))
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(
                                  color: s.status.color(context),
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Ca làm
/// Màu nút lọc: Đã làm xanh lá, Đang làm xanh dương, Chưa làm đỏ.
Color _filterColor(BuildContext context, ShiftStatus st) =>
    st == ShiftStatus.planned
        ? context.appColors.stockLow
        : st.color(context);

const _statusOrder = [
  ShiftStatus.done,
  ShiftStatus.inProgress,
  ShiftStatus.planned,
];

/// Lọc Ca làm: Tuần / Tháng / Vụ (bấm lại để chọn ngày / vụ) và 3 trạng thái.
/// Màn lớn đặt ngang: hai cụm nổi. Màn khác: hai hàng trong thanh chức năng, hàng
/// trạng thái nằm phía nội dung.
class _ShiftFilter extends ConsumerWidget {
  const _ShiftFilter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const period = PeriodBar(shifts: true);
    const status = _StatusRow();
    if (context.floatTools) return const FloatRow(children: [status, period]);
    final tabBottom =
        ref.watch(appSettingsProvider.select((s) => s.tabBarPos)) ==
            TabBarPos.bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: tabBottom ? const [status, period] : const [period, status],
    );
  }
}

/// 3 ô Đã làm / Đang làm / Chưa làm kèm số ca trong kỳ.
class _StatusRow extends ConsumerWidget {
  const _StatusRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final span = ref.watch(shiftSpanProvider);
    final inSpan = shiftsInSpan(
        ref.watch(shiftsProvider), span, ShiftStatus.values.toSet());
    final statuses = ref.watch(shiftStatusFilterProvider);
    int countOf(ShiftStatus st) => inSpan
        .where((s) =>
            s.status == st ||
            (st == ShiftStatus.done && s.status == ShiftStatus.endedEarly))
        .length;
    final toggles = [
      for (final st in _statusOrder)
        _StatusToggle(
          status: st,
          count: countOf(st),
          selected: statuses.contains(st),
          onTap: () => ref.read(shiftStatusFilterProvider.notifier).toggle(st),
        ),
    ];
    if (context.floatTools) return FloatGroup(children: toggles);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: ChoiceTray(
        bar: true,
        child: Row(children: [for (final t in toggles) Expanded(child: t)]),
      ),
    );
  }
}

class _ShiftListView extends ConsumerStatefulWidget {
  const _ShiftListView();

  @override
  ConsumerState<_ShiftListView> createState() => _ShiftListViewState();
}

class _ShiftListViewState extends ConsumerState<_ShiftListView> {
  /// Nút Quá hạn đang bật: chỉ hiện ca quá hạn, kể cả ngoài kỳ đang xem.
  bool _lateOnly = false;

  @override
  Widget build(BuildContext context) {
    final span = ref.watch(shiftSpanProvider);
    final statuses = ref.watch(shiftStatusFilterProvider);
    final all = ref.watch(shiftsProvider);
    final late = statuses.contains(ShiftStatus.planned)
        ? overdueShifts(all, DateTime.now())
        : const <Shift>[];
    final lateOnly = _lateOnly && late.isNotEmpty;
    final shifts = lateOnly ? late : shiftsInSpan(all, span, statuses);
    final groups = groupByStatus(shifts);
    final total = shifts.fold<int>(0, (s, e) => s + e.totalCost);
    // Nhắc tưới là việc của hôm nay: xem kỳ khác hoặc tắt Chưa làm thì ẩn.
    final water = !lateOnly && span.contains(DateTime.now()) &&
            ref.watch(shiftStatusFilterProvider).contains(ShiftStatus.planned)
        ? ref.watch(waterReminderProvider)
        : null;
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 720 ? 2 : 1);
      return CustomScrollView(
        primary: false,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GroupHeader(
                lateOnly
                    ? '{0} ca quá hạn · mọi ngày'.trf([shifts.length])
                    : '{0} ca · {1}'.trf([shifts.length, span.label]),
                trailing: 'Tổng chi {0}'.trf([VnFormat.moneyCompact(total)]),
              ),
            ),
          ),
          if (water != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SizedBox(
                    height: 64, child: WaterReminderTile(advice: water)),
              ),
            ),
          if (shifts.isEmpty && late.isNotEmpty)
            SliverToBoxAdapter(
              child: _StatusHeader(
                status: ShiftStatus.planned,
                count: 0,
                late: late.length,
                lateOnly: lateOnly,
                onLate: () => setState(() => _lateOnly = !lateOnly),
              ),
            ),
          if (shifts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyHint('Chưa có ca nào trong khoảng này.'.tr,
                  icon: Icons.event_note_outlined),
            )
          else ...[
            // Còn ca quá hạn ngoài kỳ: mục Chưa làm vẫn hiện để có nút Quá hạn.
            if (late.isNotEmpty && !groups.containsKey(ShiftStatus.planned))
              SliverToBoxAdapter(
                child: _StatusHeader(
                  status: ShiftStatus.planned,
                  count: 0,
                  late: late.length,
                  lateOnly: lateOnly,
                  onLate: () => setState(() => _lateOnly = !lateOnly),
                ),
              ),
            for (final MapEntry(key: st, value: list) in groups.entries) ...[
            SliverToBoxAdapter(
              child: _StatusHeader(
                status: st,
                count: list.length,
                late: st == ShiftStatus.planned ? late.length : 0,
                lateOnly: lateOnly,
                onLate: () => setState(() => _lateOnly = !lateOnly),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisExtent: 72,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: list.length,
                itemBuilder: (context, i) => ShiftTile(
                    key: ValueKey(list[i].id), shift: list[i]),
              ),
            ),
            ],
            SliverToBoxAdapter(
              child: SizedBox(
                  height: 8 + MediaQuery.paddingOf(context).bottom),
            ),
          ],
        ],
      );
    });
  }
}

/// Đầu mục Chưa làm / Đang làm / Đã làm kèm số ca; mục Chưa làm có nút Quá hạn.
class _StatusHeader extends StatelessWidget {
  const _StatusHeader({
    required this.status,
    required this.count,
    required this.late,
    required this.lateOnly,
    required this.onLate,
  });

  final ShiftStatus status;
  final int count;
  final int late;
  final bool lateOnly;
  final VoidCallback onLate;

  @override
  Widget build(BuildContext context) {
    final c = _filterColor(context, status);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        height: 44,
        child: Row(children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${status.label} · $count',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700, color: c),
            ),
          ),
          if (late > 0)
            Material(
              color: Colors.transparent,
              // Phẳng: ô chưa bật không có nền, thêm viền cho ra nút.
              shape: StadiumBorder(
                side: ChoiceStyle.of(context).glass
                    ? BorderSide.none
                    : BorderSide(
                        color: Theme.of(context)
                            .colorScheme
                            .error
                            .withValues(alpha: 0.45)),
              ),
              child: ChoicePlate(
                selected: lateOnly,
                round: true,
                height: 32,
                tint: Theme.of(context).colorScheme.error,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onTap: onLate,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(lateOnly ? Icons.close_rounded : Icons.schedule_rounded,
                      size: 16),
                  const SizedBox(width: 6),
                  Text('Quá hạn {0}'.trf([late]), maxLines: 1),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Ô bật/tắt một trạng thái ca: phủ màu trạng thái khi bật; kèm số ca trong khoảng.
class _StatusToggle extends StatelessWidget {
  const _StatusToggle({
    required this.status,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final ShiftStatus status;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _filterColor(context, status);
    final float = context.floatTools;
    final label = Text(
      '${status.label} $count',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: c),
    );
    final row = Row(
      mainAxisSize: float ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(selected ? Icons.check_circle : Icons.circle_outlined,
            size: 16, color: c),
        const SizedBox(width: 4),
        if (float) label else Flexible(child: label),
      ],
    );
    return ChoicePlate(
      selected: selected,
      bare: true,
      round: true,
      tint: c,
      onTap: onTap,
      height: float ? FloatButton.size - 8 : 34,
      padding: EdgeInsets.symmetric(horizontal: float ? 9 : 6),
      child: row,
    );
  }
}

// ---------------------------------------------------------------- Thống kê
const diaryStatsLayout = DashPageSpec('diary', [
  TileConf('month', 1, 1),
  TileConf('cost', 1, 1),
  TileConf('status', 2, 1),
  TileConf('water', 2, 1),
  TileConf('byType', 4, 2),
]);

String _minutesText(int m) {
  if (m < 60) return '{0} phút'.trf([m]);
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '{0} giờ'.trf([h]) : '{0} giờ {1} phút'.trf([h, r]);
}

/// Thống kê › Việc: ca làm theo loại, trạng thái, tưới… trong khoảng đã chọn.
class WorkStatsView extends ConsumerWidget {
  const WorkStatsView({super.key});

  void _openType(BuildContext context, String label, List<Shift> list) {
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('{0} · {1} lần'.trf([label, list.length]),
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: list.length,
                separatorBuilder: (c, i) => const SizedBox(height: 8),
                itemBuilder: (c, i) => SizedBox(
                    height: 72, child: ShiftTile(shift: list[i])),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shifts = ref.watch(shiftsProvider);
    // Kỳ chung của Thống kê (Tuần / Tháng / Vụ / Tùy chỉnh).
    final span = ref.watch(moneySpanProvider);
    final month = [
      for (final s in shifts)
        if (span.contains(s.date)) s,
    ]..sort((a, b) => b.date.compareTo(a.date));
    final worked = [
      for (final s in month)
        if (s.status != ShiftStatus.planned) s,
    ];
    final monthCost = worked.fold<int>(0, (sum, s) => sum + s.totalCost);
    final byStatus = <ShiftStatus, int>{};
    for (final s in month) {
      byStatus[s.status] = (byStatus[s.status] ?? 0) + 1;
    }
    final done = [
      for (final s in month)
        if (s.status == ShiftStatus.done || s.status == ShiftStatus.endedEarly) s,
    ];
    final stats = WorkStats.of(done);
    final watered = [
      for (final s in done)
        if ((s.waterMin ?? 0) > 0) s,
    ];
    void list(String title, List<Shift> l) =>
        showShiftListSheet(context, title, l);
    final entries = stats.byType.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCount = entries.isEmpty ? 1 : entries.first.value;
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final pies = ref.watch(pieTilesProvider);

    return DashGrid(
      page: diaryStatsLayout,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      tiles: [
        DashTileDef(
          id: 'month',
          label: 'Ca trong kỳ'.tr,
          icon: Icons.event_available_outlined,
          builder: (context, w, h) => DashStat(
            title: 'Ca · {0}'.trf([span.label]),
            value: '${month.length}',
            onTap: () => list('Ca trong kỳ'.tr, month),
            caption:
                'Đã làm {0}'.trf([(byStatus[ShiftStatus.done] ?? 0) + (byStatus[ShiftStatus.endedEarly] ?? 0)]),
          ),
        ),
        DashTileDef(
          id: 'cost',
          label: 'Chi ca làm'.tr,
          icon: Icons.payments_outlined,
          builder: (context, w, h) => DashStat(
            title: 'Chi ca làm · {0}'.trf([span.label]),
            onTap: () => list('Ca đã làm'.tr, worked),
            value: VnFormat.moneyCompact(monthCost),
            color: context.appColors.moneyOut,
          ),
        ),
        DashTileDef(
          id: 'status',
          label: 'Trạng thái ca'.tr,
          icon: Icons.donut_small_outlined,
          maxH: 2,
          builder: (context, w, h) => w < 2
              ? TinyCard(
                  icon: Icons.donut_small_outlined,
                  title: 'Trạng thái ca'.tr,
                  value: '${month.length}',
                  sub: span.label,
                  more: [
                    for (final st in ShiftStatus.values)
                      '${st.label}: ${byStatus[st] ?? 0}',
                  ],
                  h: h,
                  onTap: () => list('Ca trong kỳ'.tr, month),
                )
              : DashCard(
            title: 'Trạng thái ca · {0}'.trf([span.label]),
            action: month.isEmpty ? null : const PieToggle('work.status'),
            child: month.isNotEmpty && pies.contains('work.status')
                ? SharePie([
                    for (final st in ShiftStatus.values)
                      PieSlice(st.label, byStatus[st] ?? 0,
                          '${byStatus[st] ?? 0}',
                          color: st.color(context),
                          onTap: () => list(st.label, [
                                for (final s in month)
                                  if (s.status == st) s,
                              ])),
                  ])
                : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final st in ShiftStatus.values)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => list(st.label, [
                        for (final s in month)
                          if (s.status == st) s,
                      ]),
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(st.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant)),
                        Text('${byStatus[st] ?? 0}',
                            style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: st.color(context))),
                      ],
                    ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        DashTileDef(
          id: 'water',
          label: 'Thời gian tưới'.tr,
          icon: Icons.water_drop_outlined,
          builder: (context, w, h) => DashStat(
            title: 'Thời gian tưới · {0}'.trf([span.label]),
            onTap: () => list('Ca tưới'.tr, watered),
            value: '{0} lần'.trf([stats.waterCount]),
            caption: stats.waterCount == 0
                ? 'Chưa ghi phút tưới.'.tr
                : 'Tổng {0} · TB {1} phút/lần'.trf([_minutesText(stats.waterMinutes), stats.waterAvg.round()]),
          ),
        ),
        DashTileDef(
          id: 'byType',
          label: 'Số lần theo loại việc'.tr,
          icon: Icons.bar_chart_rounded,
          builder: (context, w, h) => w < 2
              ? TinyCard(
                  icon: Icons.bar_chart_rounded,
                  title: 'Theo loại việc'.tr,
                  value: '${done.length}',
                  sub: span.label,
                  onTap: () => list('Ca đã làm'.tr, done),
                  more: [
                    for (final e in entries.take(3))
                      '${WorkType.labelOf(e.key)}: ${e.value}',
                  ],
                  h: h,
                )
              : DashCard(
            title: 'Số lần làm theo loại việc · {0}'.trf([span.label]),
            action: entries.isEmpty ? null : const PieToggle('work.byType'),
            child: entries.isEmpty
                ? Text('Chưa có ca đã làm.'.tr)
                : pies.contains('work.byType')
                ? SharePie([
                    for (final e in entries)
                      PieSlice(WorkType.labelOf(e.key), e.value, '${e.value}',
                          onTap: () => _openType(
                                context,
                                WorkType.labelOf(e.key),
                                [
                                  for (final s in done)
                                    if (s.workCodes.contains(e.key)) s,
                                ],
                              )),
                  ], formatRest: (v) => '$v')
                : DashFitList(
                    itemExtent: 26,
                    gap: 4,
                    children: [
                      for (final e in entries)
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _openType(
                            context,
                            WorkType.labelOf(e.key),
                            [
                              for (final s in done)
                                if (s.workCodes.contains(e.key)) s,
                            ],
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 110,
                                child: Text(WorkType.labelOf(e.key),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: e.value / maxCount,
                                    minHeight: 12,
                                    backgroundColor:
                                        scheme.surfaceContainerHigh,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 36,
                                child: Text('${e.value}',
                                    textAlign: TextAlign.end),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

/// Cuộn như thường nhưng khóa hẳn khi nội dung vừa khung nhìn (trang cố định).
