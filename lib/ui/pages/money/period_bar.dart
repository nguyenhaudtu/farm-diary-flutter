import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/money_rules.dart';
import '../../../state/money_period.dart';
import '../../widgets/function_strip.dart' show StripAction;
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/app_date_picker.dart';

/// Thanh chọn kỳ dùng chung Tiền · Thống kê · Nhật ký › Ca làm: một hàng
/// Tuần / Tháng / Vụ (3 nút bằng nhau). Bấm lần đầu: chuyển sang kỳ đó; bấm
/// lại nút đang chọn: chọn ngày đầu (Tuần 7 ngày, Tháng 28–31 ngày) hoặc vụ.
class PeriodBar extends ConsumerWidget {
  const PeriodBar({super.key, this.shifts = false});

  /// true: kỳ riêng của Nhật ký › Ca làm; false: kỳ chung Tiền / Thống kê.
  final bool shifts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(periodProviderOf(shifts));
    final span = ref.watch(shifts ? shiftSpanProvider : moneySpanProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        children: [
          for (final (i, k) in MoneyPeriodKind.values.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Tooltip(
                message: p.kind == k
                    ? '{0} · bấm lần nữa để chọn {1}'.trf([
                        span.label,
                        k == MoneyPeriodKind.season ? 'vụ'.tr : 'ngày đầu'.tr,
                      ])
                    : k.label,
                child: ChoiceChip(
                  labelPadding: EdgeInsets.zero,
                  label: SizedBox(
                    width: double.infinity,
                    child: p.kind == k
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                      periodChipLabel(p, span, DateTime.now()),
                                      maxLines: 1),
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down_rounded,
                                  size: 18),
                            ],
                          )
                        : Text(k.label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                  ),
                  showCheckmark: false,
                  selected: p.kind == k,
                  onSelected: (_) => tapPeriod(context, ref, k, shifts: shifts),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

NotifierProvider<MoneyPeriodNotifier, MoneyPeriodState> periodProviderOf(
        bool shifts) =>
    shifts ? shiftPeriodProvider : moneyPeriodProvider;

/// Nhãn ngắn trên nút đang chọn: "Tuần này", "7/12–13/12", "Tháng này",
/// "11/2026", tên vụ…
String periodChipLabel(MoneyPeriodState p, DateSpan span, DateTime now) {
  final range = '${VnFormat.dayMonth(span.from)}–${VnFormat.dayMonth(span.to)}';
  switch (p.kind) {
    case MoneyPeriodKind.week:
      final cur = MoneyPeriod.defaultFrom(MoneyPeriodKind.week, now);
      return Day.same(span.from, cur) ? 'Tuần này'.tr : range;
    case MoneyPeriodKind.month:
      if (span.from.day != 1) return range;
      if (span.from.year == now.year && span.from.month == now.month) {
        return 'Tháng này'.tr;
      }
      return '${span.from.month}/${span.from.year}';
    case MoneyPeriodKind.season:
      return span.label;
  }
}

/// Bấm nút kỳ [k]: lần đầu chuyển kỳ, lần 2 (nút đang chọn) mở chọn ngày / vụ.
Future<void> tapPeriod(BuildContext context, WidgetRef ref, MoneyPeriodKind k,
    {bool shifts = false}) async {
  final provider = periodProviderOf(shifts);
  final p = ref.read(provider);
  final notifier = ref.read(provider.notifier);
  if (p.kind != k) {
    notifier.setKind(k);
    return;
  }
  if (k == MoneyPeriodKind.season) {
    final seasons = ref.read(moneySeasonsProvider);
    final i = await pickSeasonSheet(context, seasons, p.season);
    if (i != null) notifier.pickSeason(i);
    return;
  }
  final span = ref.read(shifts ? shiftSpanProvider : moneySpanProvider);
  final d = await pickPeriodStart(context, k, span.from);
  if (d != null) notifier.pickFrom(k, d);
}

/// Chọn ngày đầu của Tuần (xem 7 ngày) / Tháng (xem 28–31 ngày).
Future<DateTime?> pickPeriodStart(
    BuildContext context, MoneyPeriodKind k, DateTime initial) {
  final now = DateTime.now();
  return showAppDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2015),
    lastDate: DateTime(now.year + 1, 12, 31),
    helpText: k == MoneyPeriodKind.week
        ? 'Chọn ngày đầu · xem 7 ngày'.tr
        : 'Chọn ngày đầu · xem 1 tháng (28–31 ngày)'.tr,
    confirmText: 'Xem'.tr,
  );
}

/// Danh sách vụ đã ghi để chọn; trả về vị trí vụ (0 = mới nhất).
Future<int?> pickSeasonSheet(
    BuildContext context, List<MoneySeason> seasons, int current) {
  if (seasons.isEmpty) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text('Chưa có vụ nào. Thêm vụ ở Cài đặt › Vườn.'.tr)));
    return Future.value();
  }
  return showAppSheet<int>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Chọn vụ'.tr,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                for (final (i, s) in seasons.indexed)
                  ListTile(
                    selected: i == current,
                    leading: Icon(i == current
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded),
                    title: Text(s.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${VnFormat.date(s.start)} – '
                      '${s.end == null ? 'nay'.tr : VnFormat.date(s.end!)}',
                      maxLines: 1,
                    ),
                    onTap: () => Navigator.pop(ctx, i),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Màn hình lớn (cột icon): 3 nút kỳ; bấm lại nút đang chọn để chọn ngày / vụ.
List<StripAction> periodStripActions(BuildContext context, WidgetRef ref,
    {bool shifts = false}) {
  final p = ref.watch(periodProviderOf(shifts));
  final span = ref.watch(shifts ? shiftSpanProvider : moneySpanProvider);
  IconData icon(MoneyPeriodKind k) => switch (k) {
        MoneyPeriodKind.week => Icons.view_week_outlined,
        MoneyPeriodKind.month => Icons.calendar_month_outlined,
        MoneyPeriodKind.season => Icons.emoji_events_outlined,
      };
  return [
    for (final k in MoneyPeriodKind.values)
      StripAction(
        icon(k),
        p.kind == k ? '{0}: {1}'.trf([k.label, span.label]) : k.label,
        () => tapPeriod(context, ref, k, shifts: shifts),
        on: p.kind == k,
      ),
  ];
}
