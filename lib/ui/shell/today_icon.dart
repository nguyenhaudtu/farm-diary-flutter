import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/services/day.dart';
import '../../domain/services/lunar.dart';
import '../../state/today_data.dart';

/// Kiểu biểu tượng cho nút Hôm nay.
enum SkyKind { sunny, cloudy, rain, storm, moon }

/// Chọn biểu tượng: ban ngày (6h-18h) theo mưa hôm nay, ban đêm theo trăng.
SkyKind skyKindFor(DateTime now, double? rainMm, double? tmax) {
  final night = now.hour < 6 || now.hour >= 18;
  if (night) return SkyKind.moon;
  final r = rainMm ?? 0;
  if (r >= 20) return SkyKind.storm;
  if (r >= 1) return SkyKind.rain;
  if (r > 0.2) return SkyKind.cloudy;
  return SkyKind.sunny;
}

/// Phần sáng của mặt trăng theo ngày âm (1..30): 0 = sóc, 0.5 = rằm.
double moonPhaseOf(int lunarDay) => ((lunarDay - 1) % 30) / 29.53;

/// Icon nút "Hôm nay": ngày theo thời tiết, đêm theo pha trăng.
class TodayTabIcon extends ConsumerWidget {
  const TodayTabIcon({super.key, required this.color, this.size = 24});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    double? rain, tmax;
    for (final r in rows) {
      if (Day.same(r.date, now)) {
        rain = r.rain;
        tmax = r.tmax;
        break;
      }
    }
    final kind = skyKindFor(now, rain, tmax);
    if (kind == SkyKind.moon) {
      final phase = moonPhaseOf(LunarDate.fromSolar(now).day);
      return SizedBox(
        key: const ValueKey('today-moon'),
        width: size,
        height: size,
        child: CustomPaint(painter: MoonPainter(phase: phase, color: color)),
      );
    }
    final icon = switch (kind) {
      SkyKind.storm => Icons.thunderstorm_outlined,
      SkyKind.rain => Icons.water_drop_outlined,
      SkyKind.cloudy => Icons.cloud_outlined,
      _ => Icons.wb_sunny_outlined,
    };
    return Icon(icon, key: ValueKey('today-$kind'), color: color, size: size);
  }
}

/// Mặt trăng nét mảnh: viền tròn + phần sáng theo pha ([phase] 0..1).
class MoonPainter extends CustomPainter {
  MoonPainter({required this.phase, required this.color});

  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 2;
    final c = size.center(Offset.zero);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = color;
    canvas.drawCircle(c, r, stroke);

    final waxing = phase < 0.5;
    final k = math.cos(2 * math.pi * phase); // 1 sóc … -1 rằm
    if ((k - 1).abs() < 0.04) return; // trăng non: chỉ còn viền
    canvas.save();
    canvas.translate(c.dx, c.dy);
    if (!waxing) canvas.scale(-1, 1); // trăng khuyết: sáng bên trái
    final top = Offset(0, -r);
    final bottom = Offset(0, r);
    final path = Path()
      ..moveTo(top.dx, top.dy)
      ..arcToPoint(bottom, radius: Radius.circular(r), clockwise: true)
      ..arcToPoint(
        top,
        radius: Radius.elliptical(math.max(k.abs() * r, 0.01), r),
        clockwise: k < 0,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(MoonPainter old) =>
      old.phase != phase || old.color != color;
}
