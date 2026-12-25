import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../state/settings/view_memory.dart';
import '../pages/overview/overview_kit.dart' show OvDonut;

/// Các ô Thống kê đang xem dạng biểu đồ tròn (nhớ theo từng ô, chỉ trên máy).
class PieTilesNotifier extends Notifier<Set<String>> {
  static const kKey = 'ui.view.stats.pie';

  @override
  Set<String> build() => {
        for (final s
            in (ref.read(viewMemoryProvider).text(kKey) ?? '').split(','))
          if (s.isNotEmpty) s,
      };

  void toggle(String id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
    ref.read(viewMemoryProvider).setText(kKey, next.join(','));
  }
}

final pieTilesProvider =
    NotifierProvider<PieTilesNotifier, Set<String>>(PieTilesNotifier.new);

/// Nút đổi qua lại giữa danh sách và biểu đồ tròn, đặt ở góc ô.
class PieToggle extends ConsumerWidget {
  const PieToggle(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(pieTilesProvider.select((s) => s.contains(id)));
    return IconButton(
      key: ValueKey('pie.$id'),
      tooltip: on ? 'Danh sách'.tr : 'Biểu đồ tròn'.tr,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(40, 36),
        maximumSize: const Size(40, 36),
        padding: EdgeInsets.zero,
      ),
      iconSize: 20,
      color: Theme.of(context).colorScheme.primary,
      icon: Icon(on
          ? Icons.format_list_bulleted_rounded
          : Icons.pie_chart_outline_rounded),
      onPressed: () => ref.read(pieTilesProvider.notifier).toggle(id),
    );
  }
}

/// Một phần của biểu đồ tròn.
class PieSlice {
  const PieSlice(this.label, this.value, this.text, {this.color, this.onTap});

  final String label;
  final num value;

  /// Giá trị đã định dạng (tiền, số ca, kg…).
  final String text;

  /// Null: lấy màu theo thứ tự trong bảng màu biểu đồ.
  final Color? color;
  final VoidCallback? onTap;
}

/// Bảng màu phân loại, thứ tự cố định, đã kiểm tra cho người mù màu.
List<Color> pieColors(Brightness b) => b == Brightness.dark
    ? const [
        Color(0xFF338CED),
        Color(0xFFE76624),
        Color(0xFF00A888),
        Color(0xFFD28E05),
        Color(0xFFE24D8B),
        Color(0xFF0AAC23),
      ]
    : const [
        Color(0xFF257DE0),
        Color(0xFFF47230),
        Color(0xFF00B894),
        Color(0xFFF2A600),
        Color(0xFFEE7FAC),
        Color(0xFF008A17),
      ];

/// Biểu đồ tròn tỉ trọng + chú giải (nhãn · giá trị · %). Quá 6 phần thì gộp
/// phần còn lại vào "Khác". Ô có chiều cao cố định: chú giải tự chia cột cho vừa.
class SharePie extends StatelessWidget {
  const SharePie(this.slices, {super.key, this.formatRest});

  final List<PieSlice> slices;

  /// Định dạng giá trị phần gộp "Khác" (mặc định: chỉ hiện %).
  final String Function(num)? formatRest;

  static const _max = 6, _row = 24.0;

  /// % từng phần, làm tròn sao cho cộng lại đúng 100.
  static List<int> percents(List<num> values) {
    final total = values.fold<num>(0, (a, b) => a + b);
    if (total <= 0) return [for (final _ in values) 0];
    final raw = [for (final v in values) v * 100 / total];
    final out = [for (final r in raw) r.floor()];
    final order = [for (var i = 0; i < raw.length; i++) i]
      ..sort((a, b) => (raw[b] - out[b]).compareTo(raw[a] - out[a]));
    var left = 100 - out.fold<int>(0, (a, b) => a + b);
    for (final i in order) {
      if (left-- <= 0) break;
      out[i]++;
    }
    return out;
  }

  List<PieSlice> _fold(ColorScheme scheme) {
    final pos = [
      for (final s in slices)
        if (s.value > 0) s,
    ];
    final colors = pieColors(scheme.brightness);
    PieSlice paint(PieSlice s, int i) => PieSlice(s.label, s.value, s.text,
        color: s.color ?? colors[i], onTap: s.onTap);
    if (pos.length <= _max) {
      return [for (final (i, s) in pos.indexed) paint(s, i)];
    }
    pos.sort((a, b) => b.value.compareTo(a.value));
    final rest = pos.skip(_max).fold<num>(0, (a, s) => a + s.value);
    return [
      for (final (i, s) in pos.take(_max).indexed) paint(s, i),
      PieSlice('Khác'.tr, rest, formatRest?.call(rest) ?? '',
          color: scheme.outline),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final list = _fold(Theme.of(context).colorScheme);
    final pct = percents([for (final s in list) s.value]);
    return LayoutBuilder(builder: (context, c) {
      final bounded = c.maxHeight.isFinite;
      final h = bounded ? c.maxHeight : math.max(120.0, list.length * _row);
      final d = math.min(math.min(h, c.maxWidth * 0.36), 168.0);
      if (d < 24) return const SizedBox.shrink();
      final rows = math.max(1, (h / _row).floor());
      final cols = (list.length / rows).ceil().clamp(1, 3);
      final perCol = math.min(rows, (list.length / cols).ceil());
      return SizedBox(
        height: h,
        child: Row(
          children: [
            OvDonut(
              values: [for (final s in list) s.value],
              colors: [for (final s in list) s.color!],
              size: d,
              stroke: d * 0.2,
            ),
            const SizedBox(width: 12),
            for (var col = 0; col < cols; col++) ...[
              if (col > 0) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = col * perCol;
                        i < math.min(list.length, (col + 1) * perCol);
                        i++)
                      _legend(context, list[i], pct[i], dense: cols > 1),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    });
  }

  Widget _legend(BuildContext context, PieSlice s, int pct,
      {required bool dense}) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final row = SizedBox(
      height: _row,
      child: Row(children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 6),
        if (!dense && s.text.isNotEmpty)
          Text('${s.text} · ', maxLines: 1, style: TextStyle(color: muted)),
        Text(pct == 0 ? '<1%' : '$pct%',
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
    return s.onTap == null
        ? row
        : InkWell(
            borderRadius: BorderRadius.circular(8), onTap: s.onTap, child: row);
  }
}
