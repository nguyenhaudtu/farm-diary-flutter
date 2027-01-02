import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/glass_style.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/i18n/i18n.dart';
import '../../../data/local/app_database.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/shift.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/recent_work.dart';
import '../../../domain/services/shift_weather.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../state/work_type_config.dart';
import '../../../state/settings/app_settings.dart';
import '../../../state/memory_data.dart';
import '../../widgets/common.dart';
import '../../widgets/shift_tile.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/glass.dart';
import '../../widgets/choice.dart';

/// Ngày cách [months] tháng về trước, giữ nguyên ngày trong tháng (cắt về cuối
/// tháng nếu tháng đó ngắn hơn, vd 31/3 → 28/2).
DateTime monthsBack(DateTime d, int months) {
  final total = d.year * 12 + (d.month - 1) - months;
  final y = total ~/ 12;
  final m = total % 12 + 1;
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d.day > last ? last : d.day);
}

/// Các mốc quay lại (nhãn, ngày) so với [base].
List<({String label, DateTime date})> memoryPoints(DateTime base) => [
      (label: 'Tuần trước'.tr, date: Day.add(base, -7)),
      (label: 'Tháng trước'.tr, date: monthsBack(base, 1)),
      (label: 'Năm trước'.tr, date: monthsBack(base, 12)),
      (label: '2 năm trước'.tr, date: monthsBack(base, 24)),
    ];

/// Lịch sử: Việc gần nhất (mỗi loại việc làm cách đây mấy ngày, bao nhiêu
/// lần) và Kỷ niệm — ngày này tuần / tháng / năm trước đã làm gì, có sự kiện gì, thời
/// tiết ra sao. Hai kiểu xem: A = dòng thời gian (các mốc xếp dọc), B = chọn
/// từng mốc rồi bước qua lại từng ngày.
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  late DateTime _base = Day.of(DateTime.now());
  int _mode = 0; // 0 = việc gần nhất, 1 = dòng thời gian, 2 = theo mốc
  int _tab = 0;
  int _offset = 0; // ngày lệch so với mốc (kiểu B)

  Future<void> _pickBase() async {
    final now = Day.of(DateTime.now());
    final d = await showAppDatePicker(
      context: context,
      initialDate: _base.isAfter(now) ? now : _base,
      firstDate: DateTime(2015),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (d != null && mounted) {
      setState(() {
        _base = Day.of(d);
        _offset = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final points = memoryPoints(_base);
    final isToday = Day.same(_base, DateTime.now());

    final header = Text(
      isToday
          ? 'Hôm nay, {0}'.trf([VnFormat.fullDate(_base)])
          : VnFormat.fullDate(_base),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context)
          .textTheme
          .titleSmall
          ?.copyWith(fontWeight: FontWeight.w800),
    );
    final modeBar = ChoiceBar<int>(
      segments: [
        ButtonSegment(
            value: 0,
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Việc gần nhất'.tr, maxLines: 1, softWrap: false))),
        ButtonSegment(
            value: 1,
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Dòng thời gian'.tr, maxLines: 1, softWrap: false))),
        ButtonSegment(
            value: 2,
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Theo mốc'.tr, maxLines: 1, softWrap: false))),
      ],
            selected: {_mode},
      onSelectionChanged: (s) => setState(() => _mode = s.first),
    );

    final Widget body = switch (_mode) {
      0 => const RecentWorkList(),
      1 => _timeline(points),
      _ => _byPoint(points),
    };

    final controls = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Expanded(child: modeBar),
        const SizedBox(width: 4),
        if (_mode != 0)
        IconButton(
          tooltip: 'Chọn ngày'.tr,
          onPressed: _pickBase,
          icon: const Icon(Icons.edit_calendar_outlined),
        ),
        if (!isToday && _mode != 0)
          IconButton(
            tooltip: 'Về hôm nay'.tr,
            onPressed: () => setState(() {
              _base = Day.of(DateTime.now());
              _offset = 0;
            }),
            icon: const Icon(Icons.today_outlined),
          ),
      ]),
    );
    final barBottom = ref.watch(appSettingsProvider.select((s) => s.tabBarPos)) ==
        TabBarPos.bottom;

    return Scaffold(
      appBar: AppBar(title: Text('Lịch sử'.tr)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              if (!barBottom) controls,
              Expanded(
                child: ListView(
                  primary: false,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    if (_mode != 0) ...[
                      header,
                    const SizedBox(height: 12),
                    ],
                    body,
                    if (_mode != 0)
                      Text(
                      'Chỉ hiển thị mốc có dữ liệu.'.tr,
                      style: TextStyle(color: scheme.outline, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (barBottom) SafeArea(top: false, child: controls),
            ],
          ),
        ),
      ),
    );
  }
  // ---- A: dòng thời gian ----
  Widget _timeline(List<({String label, DateTime date})> points) {
    return Column(
      children: [
        for (final p in points)
          _DayCard(label: p.label, date: p.date, hideWhenEmpty: true),
        _AllEmpty(dates: [for (final p in points) p.date]),
      ],
    );
  }

  // ---- B: chọn mốc, bước từng ngày ----
  Widget _byPoint(List<({String label, DateTime date})> points) {
    final tab = _tab.clamp(0, points.length - 1);
    final date = Day.add(points[tab].date, _offset);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Các mốc bằng nhau trên một hàng, chữ co cho vừa ô.
        ChoiceBar<int>(
          segments: [
            for (final (i, p) in points.indexed)
              ButtonSegment(
                value: i,
                label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(p.label, maxLines: 1, softWrap: false)),
              ),
          ],
          selected: {tab},
          onSelectionChanged: (s) => setState(() {
            _tab = s.first;
            _offset = 0;
          }),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Ngày trước'.tr,
              onPressed: () => setState(() => _offset--),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Flexible(
              child: Text(
                _offset == 0
                    ? points[tab].label
                    : '${points[tab].label} ${_offset > 0 ? '+' : ''}$_offset ${'ngày'.tr}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Ngày sau'.tr,
              onPressed: () => setState(() => _offset++),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        _DayCard(label: points[tab].label, date: date, hideWhenEmpty: false),
      ],
    );
  }
}

/// Hiện dòng "không có gì" khi mọi mốc đều trống (kiểu A).
class _AllEmpty extends ConsumerWidget {
  const _AllEmpty({required this.dates});

  final List<DateTime> dates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var any = false;
    for (final d in dates) {
      if (_content(ref, d).any) any = true;
    }
    if (any) return const SizedBox.shrink();
    return EmptyHint('Chưa có kỷ niệm cho các mốc này.'.tr,
        icon: Icons.auto_awesome_outlined);
  }
}

class _Content {
  const _Content(this.shifts, this.events, this.extra);

  final List<Shift> shifts;
  final List<({IconData icon, String text})> events;
  final MemoryExtra? extra;

  bool get any =>
      shifts.isNotEmpty ||
      events.isNotEmpty ||
      (extra?.weather != null);
}

/// Gom dữ liệu của một ngày từ các provider đồng bộ + dữ liệu phụ.
_Content _content(WidgetRef ref, DateTime date) {
  final d = Day.of(date);
  final shifts = [
    for (final s in ref.watch(shiftsProvider))
      if (Day.same(s.date, d)) s,
  ];
  final extra = ref.watch(memoryExtraProvider(d)).value;
  final events = <({IconData icon, String text})>[];
  for (final c in extra?.cycleEvents ?? const <String>[]) {
    events.add((icon: Icons.local_florist_outlined, text: c));
  }
  for (final b in ref.watch(harvestProvider)) {
    if (Day.same(b.date, d)) {
      events.add((
        icon: Icons.agriculture_outlined,
        text: 'Thu hoạch đợt {0}: {1} kg'
            .trf([b.batchNo, b.kg.toStringAsFixed(b.kg % 1 == 0 ? 0 : 1)]),
      ));
    }
  }
  for (final r in extra?.reminders ?? const <ReminderRow>[]) {
    final done = r.status == ReminderStatus.xong;
    final txt = (r.content ?? '').trim();
    events.add((
      icon: done
          ? Icons.notifications_off_outlined
          : Icons.notifications_none_rounded,
      text: '${txt.isEmpty ? 'Nhắc việc'.tr : txt} · ${r.status.label}',
    ));
  }
  for (final e in ref.watch(expensesProvider)) {
    if (Day.same(e.date, d)) {
      events.add((
        icon: Icons.receipt_long_outlined,
        text:
            '${e.name.isEmpty ? e.category : e.name}: ${VnFormat.money(e.amount)}',
      ));
    }
  }
  return _Content(shifts, events, extra);
}

class _DayCard extends ConsumerWidget {
  const _DayCard({
    required this.label,
    required this.date,
    required this.hideWhenEmpty,
  });

  final String label;
  final DateTime date;
  final bool hideWhenEmpty;

  /// Dòng thời tiết: nhiệt độ + mưa từ `weather_daily`, nếu thiếu thì lấy
  /// thời tiết ghi ở các ca.
  String? _weatherLine(_Content c) {
    final w = c.extra?.weather;
    final parts = <String>[];
    if (w != null) {
      final tmin = w.tmin, tmax = w.tmax;
      if (tmin != null && tmax != null) {
        parts.add('${tmin.round()}–${tmax.round()}°C');
      } else if (w.tmean != null) {
        parts.add('${w.tmean!.round()}°C');
      }
      final rain = w.rain ?? 0;
      parts.add(rain >= ShiftWeather.autoRainMm
          ? 'mưa {0} mm'.trf([rain.round()])
          : 'không mưa'.tr);
    }
    for (final s in c.shifts) {
      final sw = ShiftWeather.effective(s.weather, s.rainMm);
      if (sw != null && !parts.contains(sw.label)) parts.add(sw.label);
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final c = _content(ref, date);
    if (hideWhenEmpty && !c.any) return const SizedBox.shrink();
    final wline = _weatherLine(c);
    final rainy = (c.extra?.weather?.rain ?? 0) >= ShiftWeather.autoRainMm;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: GlassStyle.of(context).on ? null : scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.auto_awesome_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: scheme.primary)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  VnFormat.fullDate(date),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ]),
            if (wline != null) ...[
              const SizedBox(height: 8),
              Row(children: [
                Icon(
                    rainy
                        ? Icons.water_drop_outlined
                        : Icons.wb_sunny_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(wline,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ]),
            ],
            if (c.shifts.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final s in c.shifts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    height: 56,
                    child: ShiftTile(shift: s, showDate: false, compact: true),
                  ),
                ),
            ],
            if (c.events.isNotEmpty) ...[
              const SizedBox(height: 4),
              for (final e in c.events)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Icon(e.icon, size: 18, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(e.text,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                ),
            ],
            if (!c.any)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('Không có dữ liệu ngày này.'.tr,
                    style: TextStyle(color: scheme.outline)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Mùa vụ đang diễn ra (hoặc vụ mới nhất đã bắt đầu) — mốc đếm "lần trong vụ".
DateTime? currentSeasonStart(List<SeasonRow> seasons, DateTime now) {
  final today = Day.of(now);
  DateTime? best;
  for (final s in seasons) {
    final start = s.startDate;
    if (start == null || Day.before(today, start)) continue;
    final end = s.endDate;
    if (end != null && Day.before(end, today)) continue;
    if (best == null || start.isAfter(best)) best = start;
  }
  return best;
}

/// Việc gần nhất: mỗi loại việc một dòng (cách đây mấy ngày, số lần); chạm để
/// xổ ra số lần theo tháng và danh sách ca.
class RecentWorkList extends ConsumerStatefulWidget {
  const RecentWorkList({super.key});

  @override
  ConsumerState<RecentWorkList> createState() => _RecentWorkListState();
}

class _RecentWorkListState extends ConsumerState<RecentWorkList> {
  String? _open;

  @override
  Widget build(BuildContext context) {
    ref.watch(workTypeConfigProvider);
    final now = DateTime.now();
    final seasonStart = currentSeasonStart(
        ref.watch(seasonsStreamProvider).value ?? const [], now);
    final list = RecentWorkRules.build(ref.watch(shiftsProvider), now,
        seasonStart: seasonStart);
    if (list.isEmpty) {
      return EmptyHint('Chưa có ca nào đã làm.'.tr, icon: Icons.history_rounded);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final w in list)
          _RecentTile(
            work: w,
            open: _open == w.code,
            onTap: () => setState(() => _open = _open == w.code ? null : w.code),
          ),
      ],
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.work, required this.open, required this.onTap});

  final RecentWork work;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ago = switch (work.daysAgo) {
      0 => 'Hôm nay'.tr,
      1 => 'Hôm qua'.tr,
      final d => '{0} ngày trước'.trf([d]),
    };
    final counts = [
      '{0} lần/30 ngày'.trf([work.count30]),
      if (work.countSeason != null) '{0} lần trong vụ'.trf([work.countSeason]),
    ].join(' · ');
    return ClippedCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(work.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        '${VnFormat.date(work.last)} · $counts',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(ago,
                    style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.primary, fontWeight: FontWeight.w800)),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more_rounded),
                ),
              ]),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: open ? _details(context) : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _details(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final months = RecentWorkRules.byMonth(work.shifts);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, color: scheme.outlineVariant),
          const SizedBox(height: 8),
          _CountGrid(labels: [
            'Tổng {0} lần'.trf([work.shifts.length]),
            for (final (m, n) in months.take(5))
              '${'T{0}/{1}'.trf([m.month, m.year])}: $n',
          ]),
          const SizedBox(height: 8),
          for (final s in work.shifts.take(30))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ShiftTile(shift: s),
            ),
          if (work.shifts.length > 30)
            Text('và {0} ca cũ hơn'.trf([work.shifts.length - 30]),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.outline, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Số lần theo tháng: 3 ô bằng nhau mỗi hàng, thẳng cột.
class _CountGrid extends StatelessWidget {
  const _CountGrid({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final gap = ChoiceStyle.of(context).glass ? 8.0 : 3.0;
    return ChoiceTray(
      child: Column(spacing: gap, children: [
        for (var r = 0; r < labels.length; r += 3)
          Row(spacing: gap, children: [
            for (var i = r; i < r + 3; i++)
              Expanded(
                child: i < labels.length
                    ? ChoicePlate(
                        selected: false,
                        action: true,
                        onTap: null,
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(labels[i], maxLines: 1),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ]),
      ]),
    );
  }
}
