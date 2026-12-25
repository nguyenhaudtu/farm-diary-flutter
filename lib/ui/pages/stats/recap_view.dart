import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/services/money_rules.dart';
import '../../../domain/services/recap_rules.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/navigation/sub_tab_request.dart';
import '../../../state/recap_state.dart';
import '../../widgets/common.dart';
import '../../widgets/share_pie.dart';
import '../../../domain/models/shift.dart';
import '../../../state/data_providers.dart';
import '../money/cost_breakdown_sheet.dart';
import '../money/money_stats.dart' show SeasonHarvestSection;
import 'stat_lists.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/glass.dart';

/// Thống kê › Tổng kết: gộp Việc + Tổng chi của một kỳ, mỗi mục là một thẻ
/// (bật / tắt ở nút Tùy chọn mục).
class RecapView extends ConsumerWidget {
  const RecapView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recapProvider);
    final hidden = ref.watch(recapHiddenProvider);
    final purchase = ref.watch(costByPurchaseProvider);
    final season = ref.watch(moneySeasonPickedProvider);
    final seasonKind =
        ref.watch(moneyPeriodProvider).kind == MoneyPeriodKind.season;
    final theme = Theme.of(context);
    final pies = ref.watch(pieTilesProvider);
    bool pie(RecapSection s) => pies.contains('recap.${s.name}');
    // Mục có số liệu chia phần → có nút biểu đồ tròn.
    bool canPie(RecapSection s) => switch (s) {
          RecapSection.work => r.topWork.isNotEmpty,
          RecapSection.materials => r.materials.any((m) => m.amount > 0),
          RecapSection.cost => r.total > 0,
          RecapSection.labor => r.workers.any((w) => w.amount > 0),
          _ => false,
        };
    final worked = [
      for (final s in ref.watch(shiftsProvider))
        if (s.status != ShiftStatus.planned && r.span.contains(s.date)) s,
    ]..sort((a, b) => b.date.compareTo(a.date));
    void shifts(String title, Iterable<Shift> list) =>
        showShiftListSheet(context, title, list.toList());

    Widget card(RecapSection s) => switch (s) {
          RecapSection.overview => _overview(context, r),
          RecapSection.work => _work(context, r, worked, pie(s)),
          RecapSection.materials => _materials(context, r, pie(s)),
          RecapSection.cost => _cost(context, r, purchase, pie(s)),
          RecapSection.labor => _labor(context, r, pie(s)),
          RecapSection.weather => _weather(context, r),
          RecapSection.harvest => seasonKind
              ? SeasonHarvestSection(seasonId: season?.id, compact: true)
              : _harvest(context, r),
          RecapSection.photos => _photos(context, ref, r),
        };

    VoidCallback? tap(RecapSection s) => switch (s) {
          RecapSection.overview => () => shifts('Ca đã làm'.tr, worked),
          RecapSection.work => () => shifts('Ca đã làm'.tr, worked),
          RecapSection.materials => () =>
              showCostBreakdown(context, CostBreakdownKind.material),
          RecapSection.cost => () =>
              showCostBreakdown(context, CostBreakdownKind.all),
          RecapSection.labor => () =>
              showCostBreakdown(context, CostBreakdownKind.labor),
          RecapSection.photos => () =>
              goToSubTab(ref.read, AppTab.inventory, InventorySub.library),
          _ => null,
        };

    final cards = [
      for (final s in RecapSection.values)
        if (!hidden.contains(s))
          _RecapCard(
              section: s,
              onTap: tap(s),
              action: canPie(s) ? PieToggle('recap.${s.name}') : null,
              child: card(s)),
    ];

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Tổng kết · {0}'.trf([r.span.label]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            tooltip: 'Chọn mục hiển thị'.tr,
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _pickSections(context),
          ),
        ],
      ),
    );

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 680 ? 2 : 1);
      const side = 16.0, gap = 10.0;
      final w = (c.maxWidth - side * 2 - gap * (cols - 1)) / cols;
      return ListView(
        primary: false,
        padding: EdgeInsets.only(
            bottom: 8 + MediaQuery.paddingOf(context).bottom),
        children: [
          header,
          if (cards.isEmpty)
            SizedBox(
              height: 200,
              child: EmptyHint('Đã ẩn hết các mục. Bấm nút chỉnh để chọn lại.'.tr,
                  icon: Icons.tune_rounded),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: side),
              child: cols == 1
                  ? Column(children: [
                      for (final c in cards)
                        Padding(
                            padding: const EdgeInsets.only(bottom: gap),
                            child: c),
                    ])
                  : _Columns(cols: cols, width: w, gap: gap, children: cards),
            ),
        ],
      );
    });
  }

  // ------------------------------------------------------------ các mục

  Widget _overview(BuildContext context, Recap r) {
    final colors = context.appColors;
    final pct = r.changePct;
    return _Stats([
      ('Ca đã làm'.tr, '${r.shiftCount}', null),
      ('Ngày làm'.tr, '${r.workDays}', null),
      ('Tổng chi'.tr, VnFormat.moneyCompact(r.total), colors.moneyOut),
      (
        'So với kỳ trước'.tr,
        pct == null ? '–' : '${pct > 0 ? '+' : ''}$pct%',
        pct == null
            ? null
            : pct > 0
                ? colors.moneyOut
                : colors.moneyIn,
      ),
      if (r.planned > 0) ('Ca chưa làm'.tr, '${r.planned}', null),
      if (r.harvestKg > 0) ('Thu hoạch'.tr, '${VnFormat.number(r.harvestKg)} kg', null),
    ]);
  }

  Widget _work(BuildContext context, Recap r, List<Shift> worked, bool pie) {
    if (r.topWork.isEmpty) return _Empty('Chưa có ca nào đã làm.'.tr);
    final max = r.topWork.first.count;
    return Column(children: [
      if (pie)
        SharePie([
          for (final l in r.topWork)
            PieSlice(l.label, l.count, '{0} ca'.trf([l.count]),
                onTap: () => showShiftListSheet(context, l.label, [
                      for (final s in worked)
                        if (s.workCodes.contains(l.key)) s,
                    ])),
        ], formatRest: (v) => '{0} ca'.trf([v]))
      else
      for (final l in r.topWork.take(8))
        _BarRow(
          label: l.label,
          value: '{0} ca'.trf([l.count]),
          frac: max == 0 ? 0 : l.count / max,
          onTap: () => showShiftListSheet(context, l.label, [
            for (final s in worked)
              if (s.workCodes.contains(l.key)) s,
          ]),
        ),
      if (r.waterMin > 0)
        _Line('Tổng thời gian tưới'.tr, _minutes(r.waterMin)),
    ]);
  }

  Widget _materials(BuildContext context, Recap r, bool pie) {
    if (r.materials.isEmpty) return _Empty('Chưa dùng phân thuốc / vật tư.'.tr);
    final max = r.materials.first.amount;
    if (pie && max > 0) {
      return SharePie([
        for (final m in r.materials)
          PieSlice(m.label, m.amount, VnFormat.moneyCompact(m.amount)),
      ], formatRest: (v) => VnFormat.moneyCompact(v.toInt()));
    }
    return Column(children: [
      for (final m in r.materials.take(8))
        _BarRow(
          label: m.label,
          sub: '${VnFormat.number(m.qty)} ${m.unit}'.trim(),
          value: VnFormat.moneyCompact(m.amount),
          frac: max <= 0 ? 0 : m.amount / max,
        ),
      if (r.materials.length > 8)
        _Line('Và {0} mặt hàng khác'.trf([r.materials.length - 8]), ''),
    ]);
  }

  Widget _cost(BuildContext context, Recap r, bool purchase, bool pie) {
    if (r.total == 0 && r.prevTotal == 0) return _Empty('Chưa có khoản chi.'.tr);
    final total = r.total;
    final rows = [
      ('Phân thuốc'.tr, r.drug),
      ('Vật tư'.tr, r.supply),
      ('Công'.tr, r.labor),
      ('Chi phí khác'.tr, r.other),
    ];
    final pct = r.changePct;
    final scheme = Theme.of(context).colorScheme;
    // Cùng màu 4 nhóm với Thống kê › Tổng chi.
    final colors = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      scheme.outline,
    ];
    return Column(children: [
      if (pie && total > 0)
        SharePie([
          for (final (i, (l, v)) in rows.indexed)
            PieSlice(l, v, VnFormat.moneyCompact(v), color: colors[i]),
        ])
      else
      for (final (l, v) in rows)
        if (v > 0)
          _BarRow(
            label: l,
            sub: total == 0 ? null : '${(v * 100 / total).round()}%',
            value: VnFormat.moneyCompact(v),
            frac: total == 0 ? 0 : v / total,
          ),
      _Line('Tổng'.tr, VnFormat.money(total), bold: true),
      _Line(
        '{0}: {1}'.trf([
          'Kỳ trước'.tr,
          VnFormat.moneyCompact(r.prevTotal),
        ]),
        pct == null ? '' : (pct > 0 ? 'tăng {0}%' : 'giảm {0}%').trf([pct.abs()]),
      ),
      _Line(
          purchase
              ? 'Phân thuốc, vật tư tính theo Đã mua'.tr
              : 'Phân thuốc, vật tư tính theo Đã dùng'.tr,
          '',
          muted: true),
    ]);
  }

  Widget _labor(BuildContext context, Recap r, bool pie) {
    if (r.workers.isEmpty) return _Empty('Chưa có công làm.'.tr);
    final max = r.workers.first.amount;
    return Column(children: [
      _Line('{0} người · {1} công'.trf([r.workers.length, VnFormat.number(r.laborUnits)]),
          VnFormat.moneyCompact(r.labor),
          bold: true),
      if (pie && max > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SharePie([
            for (final w in r.workers)
              PieSlice(w.label, w.amount, VnFormat.moneyCompact(w.amount)),
          ], formatRest: (v) => VnFormat.moneyCompact(v.toInt())),
        )
      else
      for (final w in r.workers.take(6))
        _BarRow(
          label: w.label,
          sub: '{0} công'.trf([VnFormat.number(w.qty)]),
          value: VnFormat.moneyCompact(w.amount),
          frac: max <= 0 ? 0 : w.amount / max,
        ),
    ]);
  }

  Widget _weather(BuildContext context, Recap r) {
    if (r.tmin == null && r.tmax == null && r.rain == 0) {
      return _Empty('Chưa có dữ liệu thời tiết.'.tr);
    }
    return _Stats([
      ('Tổng mưa'.tr, '${VnFormat.number(r.rain.round())} mm', null),
      ('Ngày mưa'.tr, '${r.rainyDays}', null),
      (
        'Nhiệt độ'.tr,
        r.tmin == null || r.tmax == null
            ? '–'
            : '${r.tmin!.round()}–${r.tmax!.round()}°',
        null
      ),
    ]);
  }

  Widget _harvest(BuildContext context, Recap r) {
    if (r.harvestKg == 0) return _Empty('Chưa có thu hoạch trong kỳ.'.tr);
    return _Stats([
      ('Sản lượng'.tr, '${VnFormat.number(r.harvestKg)} kg', null),
      ('Doanh thu'.tr, VnFormat.moneyCompact(r.revenue), context.appColors.moneyIn),
      ('Lãi tạm'.tr, VnFormat.moneyCompact(r.revenue - r.total), null),
    ]);
  }

  Widget _photos(BuildContext context, WidgetRef ref, Recap r) {
    return Row(children: [
      Expanded(
        child: Text(
          r.photos == 0
              ? 'Chưa có ảnh trong kỳ.'.tr
              : '{0} ảnh đã chụp'.trf([r.photos]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      if (r.photos > 0)
        TextButton(
          onPressed: () => goToSubTab(ref.read, AppTab.inventory, InventorySub.library),
          child: Text('Xem Thư viện'.tr),
        ),
    ]);
  }

  static String _minutes(int m) {
    if (m < 60) return '{0} phút'.trf([m]);
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? '{0} giờ'.trf([h]) : '{0} giờ {1} phút'.trf([h, r]);
  }

  Future<void> _pickSections(BuildContext context) => showAppSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (ctx) => Consumer(builder: (ctx, ref, _) {
          final hidden = ref.watch(recapHiddenProvider);
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('Mục hiển thị trong Tổng kết'.tr,
                    style: Theme.of(ctx)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              for (final s in RecapSection.values)
                SwitchListTile(
                  dense: true,
                  secondary: Icon(_RecapCard.iconOf(s)),
                  title: Text(s.label),
                  value: !hidden.contains(s),
                  onChanged: (v) =>
                      ref.read(recapHiddenProvider.notifier).toggle(s, v),
                ),
            ],
          );
        }),
      );
}

// ---------------------------------------------------------------- khối nhỏ

class _RecapCard extends StatelessWidget {
  const _RecapCard({required this.section, required this.child, this.onTap, this.action});

  /// Nút đổi biểu đồ tròn.
  final Widget? action;
  final RecapSection section;
  final Widget child;

  /// Bấm thẻ: mở danh sách tương ứng.
  final VoidCallback? onTap;

  static IconData iconOf(RecapSection s) => switch (s) {
        RecapSection.overview => Icons.dashboard_outlined,
        RecapSection.work => Icons.event_note_outlined,
        RecapSection.materials => Icons.water_drop_outlined,
        RecapSection.cost => Icons.payments_outlined,
        RecapSection.labor => Icons.groups_outlined,
        RecapSection.weather => Icons.cloud_outlined,
        RecapSection.harvest => Icons.agriculture_outlined,
        RecapSection.photos => Icons.photo_library_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClippedCard(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(iconOf(section), size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(section.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              if (action != null) action!,
              if (onTap != null)
                Icon(Icons.chevron_right_rounded,
                    size: 20, color: theme.colorScheme.onSurfaceVariant),
            ]),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
      ),
    );
  }
}

/// Xếp thẻ thành nhiều cột, thẻ nối tiếp theo cột thấp nhất (ước lượng theo
/// thứ tự: chia lần lượt).
class _Columns extends StatelessWidget {
  const _Columns({
    required this.cols,
    required this.width,
    required this.gap,
    required this.children,
  });

  final int cols;
  final double width;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final lists = [for (var i = 0; i < cols; i++) <Widget>[]];
    for (final (i, c) in children.indexed) {
      lists[i % cols].add(Padding(padding: EdgeInsets.only(bottom: gap), child: c));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, l) in lists.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          SizedBox(width: width, child: Column(children: l)),
        ],
      ],
    );
  }
}

/// Lưới ô số: nhãn nhỏ + giá trị đậm.
class _Stats extends StatelessWidget {
  const _Stats(this.items);

  final List<(String, String, Color?)> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, c) {
      final per = c.maxWidth >= 360 ? 3 : 2;
      final w = (c.maxWidth - 8 * (per - 1)) / per;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (l, v, color) in items)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  Text(v,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: color)),
                ],
              ),
            ),
        ],
      );
    });
  }
}

/// Một hàng: tên (+ phụ) · thanh tỉ lệ · giá trị.
class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.value,
    required this.frac,
    this.sub,
    this.onTap,
  });

  final VoidCallback? onTap;
  final String label;
  final String? sub;
  final String value;
  final double frac;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: label),
                  if (sub != null && sub!.isNotEmpty)
                    TextSpan(text: ' · $sub', style: muted),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: frac.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return InkWell(
        borderRadius: BorderRadius.circular(8), onTap: onTap, child: row);
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false, this.muted = false});

  final String label;
  final String value;
  final bool bold;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = muted
        ? theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant)
        : TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        Expanded(
          child: Text(label,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
        if (value.isNotEmpty) Text(value, style: style),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(text,
        style: theme.textTheme.bodyMedium
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant));
  }
}
