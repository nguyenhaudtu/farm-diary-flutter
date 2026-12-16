// Xuất ảnh icon Android / web từ bộ vẽ logo. Chạy tay khi đổi logo:
//   $env:MAKE_ICONS='1'; flutter test test/tool/make_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart' show Rect, Canvas, Paint, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:farm_diary/ui/widgets/app_logo.dart';

Future<void> _png(String path, int px, void Function(Canvas c) draw) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()));
  draw(c);
  final img = await rec.endRecording().toImage(px, px);
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bd!.buffer.asUint8List());
}

void main() {
  testWidgets('make icons', (tester) async {
    await tester.runAsync(() async {
      const res = 'android/app/src/main/res';
      for (final l in AppLogo.values) {
        // Lớp trước của icon thích ứng (108dp × 4): logo có đổ bóng, vùng an toàn ở giữa.
        await _png('$res/drawable-nodpi/ic_logo_${l.code}_fg.png', 432, (c) {
          c.translate(72, 72);
          LogoPainter(l, background: false).paint(c, const Size(288, 288));
        });
        // Icon cũ (Android < 8): ô bo góc đủ nền.
        final sizes = l == AppLogo.notebook
            ? {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
            : {'xxxhdpi': 192};
        for (final e in sizes.entries) {
          final name = l == AppLogo.notebook ? 'ic_launcher' : 'ic_logo_${l.code}';
          await _png('$res/mipmap-${e.key}/$name.png', e.value, (c) {
            LogoPainter(l).paint(c, Size(e.value.toDouble(), e.value.toDouble()));
          });
        }
      }
      // Web: logo mặc định.
      const l = AppLogo.notebook;
      for (final px in [192, 512]) {
        await _png('web/icons/Icon-$px.png', px, (c) {
          const LogoPainter(l).paint(c, Size(px.toDouble(), px.toDouble()));
        });
        await _png('web/icons/Icon-maskable-$px.png', px, (c) {
          c.drawRect(Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()),
              Paint()..color = l.background);
          c.translate(px * 0.14, px * 0.14);
          const LogoPainter(l, background: false)
              .paint(c, Size(px * 0.72, px * 0.72));
        });
      }
      await _png('web/favicon.png', 64, (c) {
        const LogoPainter(l, shadow: false).paint(c, const Size(64, 64));
      });
    });
  }, skip: Platform.environment['MAKE_ICONS'] == null);
}
