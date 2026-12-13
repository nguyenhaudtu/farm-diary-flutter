import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/i18n/i18n.dart';
import '../../../data/local/app_database.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/shift.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/shift_weather.dart';
import '../../../state/data_providers.dart';
import '../../../state/settings/app_settings.dart';
import '../../../state/memory_data.dart';
import '../../widgets/common.dart';
import '../../widgets/shift_tile.dart';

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

/// Kỷ niệm: ngày này tuần / tháng / năm trước đã làm gì, có sự kiện gì, thời
/// tiết ra sao. Hai kiểu xem: A = dòng thời gian (các mốc xếp dọc), B = chọn
/// từng mốc rồi bước qua lại từng ngày.
class MemoryPage extends ConsumerStatefulWidget {
  const MemoryPage({super.key});

  @override
  ConsumerState<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends ConsumerState<MemoryPage> {
  late DateTime _base = Day.of(DateTime.now());
  int _mode = 0; // 0 = dòng thời gian, 1 = theo mốc
  int _tab = 0;
  int _offset = 0; // ngày lệch so với mốc (kiểu B)

  Future<void> _pickBase() async {
    final now = Day.of(DateTime.now());
    final d = await showDatePicker(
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
    final modeBar = SegmentedButton<int>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
            value: 0,
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Dòng thời gian'.tr, maxLines: 1, softWrap: false))),
        ButtonSegment(
            value: 1,
            label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Theo mốc'.tr, maxLines: 1, softWrap: false))),
      ],
      style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8))),
      selected: {_mode},
      onSelectionChanged: (s) => setState(() => _mode = s.first),
    );

    final Widget body = _mode == 0 ? _timeline(points) : _byPoint(points);

    final controls = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Expanded(child: modeBar),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Chọn ngày'.tr,
          onPressed: _pickBase,
          icon: const Icon(Icons.edit_calendar_outlined),
        ),
        if (!isToday)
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
      appBar: AppBar(title: Text('Kỷ niệm'.tr)),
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
                    header,
                    const SizedBox(height: 12),
                    body,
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
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (i, p) in points.indexed)
              ChoiceChip(
                label: Text(p.label),
                selected: i == tab,
                onSelected: (_) => setState(() {
                  _tab = i;
                  _offset = 0;
                }),
              ),
          ],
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
      color: scheme.surfaceContainerLow,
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
