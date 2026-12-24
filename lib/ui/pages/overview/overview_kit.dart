import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/glass.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../state/layout/overview_layout.dart';

/// Bảng màu chuỗi số liệu theo giao diện (sáng/tối đều rõ).
List<Color> ovSeries(ColorScheme s) => [
      s.primary,
      s.tertiary,
      s.secondary,
      Color.alphaBlend(s.error.withValues(alpha: 0.75), s.surface),
      s.outline,
    ];

/// Đánh dấu nội dung widget đang nằm trong khung chi tiết: bỏ khung kính và
/// thao tác chạm của [OvCard].
class OvPlain extends InheritedWidget {
  const OvPlain({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OvPlain>() != null;

  @override
  bool updateShouldNotify(OvPlain old) => false;
}

/// Khung chung của một widget Tổng quan: biểu tượng + tên + (nút kỳ) + nội dung.
class OvCard extends StatelessWidget {
  const OvCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.accent,
    this.onTap,
    this.trailing,
    this.pad = 14,
  });

  final IconData icon;
  final String title;
  final Widget child;
  final Color? accent;
  final VoidCallback? onTap;
  final Widget? trailing;
  final double pad;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = accent ?? scheme.primary;
    final plain = OvPlain.of(context);
    Widget shell(Widget child) => plain
        ? child
        : GlassPanel(child: InkWell(onTap: onTap, child: child));
    return shell(
          Padding(
            padding: plain ? EdgeInsets.zero : EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(builder: (context, head) => Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: c.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(icon, size: 16, color: c),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
                              ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant)),
                    ),
                    if (trailing != null)
                      // Ô hẹp hoặc chữ dài: cụm bên phải tự thu nhỏ, không tràn.
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: head.maxWidth * 0.62),
                        child:
                            FittedBox(fit: BoxFit.scaleDown, child: trailing!),
                      ),
                  ],
                )),
                const SizedBox(height: 8),
                Expanded(child: child),
              ],
            ),
          ),
    );
  }
}

/// Con số chính: to, đậm, một dòng, tự thu nhỏ nếu hẹp.
class OvBig extends StatelessWidget {
  const OvBig(this.text, {super.key, this.size = 30, this.color});
  final String text;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text,
          maxLines: 1,
          style: TextStyle(
              fontSize: size,
              height: 1.1,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: color ?? Theme.of(context).colorScheme.onSurface)),
    );
  }
}

class OvText extends StatelessWidget {
  const OvText(this.text,
      {super.key, this.strong = false, this.color, this.size = 12});
  final String text;
  final bool strong;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: size,
            height: 1.25,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
            color: color ??
                (strong ? scheme.onSurface : scheme.onSurfaceVariant)));
  }
}

/// Phần trăm tăng giảm so với kỳ trước. [upIsBad]: tăng là xấu (chi phí, nợ).
class OvDelta extends StatelessWidget {
  const OvDelta(this.pct, {super.key, this.upIsBad = false});
  final double? pct;
  final bool upIsBad;

  @override
  Widget build(BuildContext context) {
    final p = pct;
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    if (p == null) {
      return OvText('Chưa có kỳ trước'.tr, size: 11);
    }
    final up = p >= 0;
    final bad = up == upIsBad && p.abs() >= 0.5;
    final good = up != upIsBad && p.abs() >= 0.5;
    final c = bad
        ? app.moneyOut
        : good
            ? app.moneyIn
            : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 12, color: c),
          const SizedBox(width: 2),
          Text('${p.abs().round()}%',
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w800, color: c)),
        ],
      ),
    );
  }
}

/// Các nút viên thuốc Tuần · Tháng · Vụ · Năm: kỳ của widget. Bấm lại nút
/// đang chọn thì xem tất cả thời gian.
class OvPills extends ConsumerWidget {
  const OvPills(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(ovWidgetPeriodProvider(id));
    final scheme = Theme.of(context).colorScheme;
    Widget pill(OvPeriod p) {
      final on = cur == p;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ref.read(ovPeriodsProvider.notifier).select(id, p),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: on ? 1 : 0),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(p.label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: on ? scheme.onPrimary : scheme.onSurfaceVariant)),
        ),
      );
    }

    // Năm nút liền trong một khung, nút đang chọn sáng lên.
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final p in OvPeriod.values) pill(p),
      ]),
    );
  }
}

/// Thanh chồng chia theo tỉ lệ.
class OvStackBar extends StatelessWidget {
  const OvStackBar(this.values, this.colors, {super.key, this.height = 10});
  final List<num> values;
  final List<Color> colors;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = values.fold<num>(0, (a, b) => a + b);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: total <= 0
            ? ColoredBox(color: scheme.surfaceContainerHighest)
            : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i < values.length; i++)
                  if (values[i] > 0)
                    Expanded(
                      flex: math.max(1, (values[i] * 1000 / total).round()),
                      child: Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 1.5),
                        child: ColoredBox(color: colors[i]),
                      ),
                    ),
              ]),
      ),
    );
  }
}

/// Một dòng chú giải: chấm màu + nhãn + giá trị.
class OvLegend extends StatelessWidget {
  const OvLegend(this.color, this.label, this.value,
      {super.key, this.stacked = false});
  final Color color;
  final String label;
  final String value;

  /// Nhãn ở trên, giá trị đậm ở dưới (chỗ hẹp, không bị cắt nhãn).
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            dot,
            const SizedBox(width: 5),
            Expanded(child: OvText(label, size: 11)),
          ]),
          const SizedBox(height: 1),
          Padding(
            padding: const EdgeInsets.only(left: 13),
            child: OvText(value, strong: true, size: 12.5),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Flexible(child: OvText(label, size: 11)),
        const SizedBox(width: 4),
        Flexible(child: OvText(value, strong: true, size: 11)),
      ],
    );
  }
}

/// Thanh ngang so sánh (xếp hạng): nhãn · thanh · giá trị.
class OvRankRow extends StatelessWidget {
  const OvRankRow({
    super.key,
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
    this.onTap,
    this.labelW = 74,
  });
  final double labelW;
  final String label;
  final String value;
  final double fraction;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        children: [
          SizedBox(width: labelW, child: OvText(label, size: 12)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(children: [
                Container(height: 8, color: scheme.surfaceContainerHighest),
                FractionallySizedBox(
                  widthFactor: fraction.clamp(0.04, 1.0),
                  child: Container(height: 8, color: color),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 40, maxWidth: 70),
            child: Align(
                alignment: Alignment.centerRight,
                child: OvText(value, strong: true, size: 12)),
          ),
        ],
      ),
    );
  }
}

/// Vòng tròn tiến độ / tỉ trọng.
class OvDonut extends StatelessWidget {
  const OvDonut({
    super.key,
    required this.values,
    required this.colors,
    this.size = 84,
    this.stroke = 11,
    this.child,
  });
  final List<num> values;
  final List<Color> colors;
  final double size;
  final double stroke;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DonutPainter(
            values, colors, stroke, scheme.surfaceContainerHighest),
        child: Center(child: child),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.colors, this.stroke, this.track);
  final List<num> values;
  final List<Color> colors;
  final double stroke;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    final total = values.fold<num>(0, (a, b) => a + b);
    if (total <= 0) return;
    var start = -math.pi / 2;
    final gap = values.where((v) => v > 0).length > 1 ? 0.05 : 0.0;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = (values[i] / total) * math.pi * 2;
      canvas.drawArc(rect, start + gap / 2, math.max(0.001, sweep - gap), false,
          p..color = colors[i]);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) =>
      o.values != values || o.colors != colors || o.track != track;
}

/// Cột theo thời gian; cột cuối được tô đậm.
class OvColumns extends StatelessWidget {
  const OvColumns({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.highlight,
  });
  final List<double> values;
  final List<String> labels;
  final Color color;

  /// Chỉ số cột tô đậm (mặc định cột cuối).
  final int? highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxV = values.fold<double>(0, math.max);
    final hi = highlight ?? values.length - 1;
    return LayoutBuilder(builder: (context, c) {
      final labelH = labels.isEmpty ? 0.0 : 16.0;
      final plotH = math.max(0.0, c.maxHeight - labelH);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      height:
                          maxV <= 0 ? 3 : math.max(3, plotH * values[i] / maxV),
                      decoration: BoxDecoration(
                        color: i == hi ? color : color.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    if (labels.isNotEmpty)
                      SizedBox(
                        height: labelH,
                        child: Center(
                          child: Text(labels[i],
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: i == hi
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: i == hi
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// Thông báo khi chưa có dữ liệu.
class OvEmpty extends StatelessWidget {
  const OvEmpty(this.text, {super.key, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurfaceVariant;
    return LayoutBuilder(builder: (context, box) {
      final roomy = box.maxHeight >= 70;
      final big = box.maxHeight >= 150;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null && roomy) ...[
              Icon(icon, size: big ? 34 : 24, color: c.withValues(alpha: 0.5)),
              SizedBox(height: big ? 8 : 4),
            ],
            Text(text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: c)),
          ],
        ),
      );
    });
  }
}

/// Cung mặt trời trong ngày: bình minh – nắng đỉnh – hoàng hôn, chấm vàng là
/// vị trí hiện tại.
class OvSunArc extends StatelessWidget {
  const OvSunArc({
    super.key,
    required this.sunrise,
    required this.noon,
    required this.sunset,
    required this.nowMin,
    required this.color,
    this.arcHeight = 54,
    required this.labels,
  });

  /// Phút kể từ 0h.
  final int sunrise;
  final int noon;
  final int sunset;
  final int nowMin;
  final Color color;
  final double arcHeight;

  /// [Bình minh, Nắng đỉnh, Hoàng hôn].
  final List<String> labels;

  static String _t(int m) {
    final x = m % 1440;
    return '${(x ~/ 60).toString().padLeft(2, '0')}:${(x % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final f = sunset <= sunrise
        ? 0.0
        : ((nowMin - sunrise) / (sunset - sunrise)).clamp(0.0, 1.0);
    final up = nowMin >= sunrise && nowMin <= sunset;
    Widget col(String label, int m, CrossAxisAlignment a) => Column(
          crossAxisAlignment: a,
          mainAxisSize: MainAxisSize.min,
          children: [
            OvText(_t(m), strong: true, size: 12),
            OvText(label, size: 10),
          ],
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: arcHeight,
          width: double.infinity,
          child: CustomPaint(
            painter: _SunArcPainter(
              f: f,
              up: up,
              color: color,
              track: scheme.surfaceContainerHighest,
              glow: scheme.surface,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            col(labels[0], sunrise, CrossAxisAlignment.start),
            col(labels[1], noon, CrossAxisAlignment.center),
            col(labels[2], sunset, CrossAxisAlignment.end),
          ],
        ),
      ],
    );
  }
}

class _SunArcPainter extends CustomPainter {
  _SunArcPainter({
    required this.f,
    required this.up,
    required this.color,
    required this.track,
    required this.glow,
  });
  final double f;
  final bool up;
  final Color color;
  final Color track;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 8.0;
    final rx = size.width / 2 - pad;
    final base = size.height - 4;
    final ry = base - 8;
    final cx = size.width / 2;
    final rect = Rect.fromLTRB(cx - rx, base - ry, cx + rx, base + ry);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, p..color = track);
    // Đường chân trời.
    canvas.drawLine(Offset(pad - 4, base), Offset(size.width - pad + 4, base),
        Paint()
          ..color = track
          ..strokeWidth = 1);
    if (f > 0) {
      canvas.drawArc(
          rect,
          math.pi,
          math.pi * f,
          false,
          p
            ..shader = LinearGradient(colors: [
              color.withValues(alpha: 0.4),
              color,
            ]).createShader(rect)
            ..color = color);
      p.shader = null;
    }
    final t = math.pi * f;
    final pos = Offset(cx - rx * math.cos(t), base - ry * math.sin(t));
    if (up) {
      canvas.drawCircle(
          pos, 11, Paint()..color = color.withValues(alpha: 0.22));
    }
    canvas.drawCircle(pos, 5.5, Paint()..color = up ? color : track);
    canvas.drawCircle(
        pos,
        5.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = glow);
  }

  @override
  bool shouldRepaint(_SunArcPainter o) =>
      o.f != f || o.up != up || o.color != color || o.track != track;
}

/// Chỉ số UV: màu và mức theo thang WHO.
class OvUvChip extends StatelessWidget {
  const OvUvChip(this.uv, {super.key, this.showLevel = true});
  final double? uv;
  final bool showLevel;

  @override
  Widget build(BuildContext context) {
    final v = uv;
    if (v == null) return const SizedBox.shrink();
    final (c, lv) = v < 3
        ? (const Color(0xFF43A047), 'Thấp'.tr)
        : v < 6
            ? (const Color(0xFFF9A825), 'Vừa'.tr)
            : v < 8
                ? (const Color(0xFFFB8C00), 'Cao'.tr)
                : v < 11
                    ? (const Color(0xFFE53935), 'Rất cao'.tr)
                    : (const Color(0xFF8E24AA), 'Cực cao'.tr);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Text(
        showLevel ? 'UV ${v.round()} · $lv' : 'UV ${v.round()}',
        maxLines: 1,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c),
      ),
    );
  }
}
