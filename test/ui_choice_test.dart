import 'package:farm_diary/core/theme/glass_style.dart';
import 'package:farm_diary/ui/widgets/choice.dart';
import 'package:farm_diary/ui/widgets/glass.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final glass in [true, false]) {
    for (final b in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E7D32), brightness: b);
      final st = ChoiceStyle(scheme, glass);
      final name = '${glass ? 'Kính' : 'Phẳng'} ${b.name}';

      testWidgets('$name: chip, nút phân đoạn, thanh lọc ở 360 không tràn',
          (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var picked = 0;
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(
            colorScheme: scheme,
            chipTheme: st.chipTheme,
            extensions: [GlassStyle(on: glass)],
          ),
          home: Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChipGroup(children: [
                  for (var i = 0; i < 9; i++)
                    ChoiceChip(
                        label: Text('Mục số $i'),
                        selected: i == 0,
                        onSelected: (_) {}),
                ]),
                StatefulBuilder(
                  builder: (context, set) => ChoiceBar<int>(
                    segments: [
                      for (var i = 0; i < 3; i++)
                        ButtonSegment(value: i, label: Text('Ô $i')),
                    ],
                    selected: {picked},
                    onSelectionChanged: (s) => set(() => picked = s.first),
                  ),
                ),
                ChoiceTray(
                  bar: true,
                  child: Row(children: [
                    Expanded(
                        child: ChoiceChip(
                            label: const Text('Tuần'),
                            selected: true,
                            onSelected: (_) {})),
                  ]),
                ),
              ],
            ),
          ),
        ));
        await tester.tap(find.text('Ô 2'));
        await tester.pumpAndSettle();
        expect(picked, 2);
        // Các hàng chip đứng sát nhau, đủ cao để bấm.
        final a = tester.getRect(find.widgetWithText(ChoiceChip, 'Mục số 0'));
        expect(a.height, greaterThanOrEqualTo(34));
        // Thanh lọc luôn có khung vì nằm đè lên nội dung.
        expect(find.byType(GlassPill), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      test('$name: ô chọn khác ô chưa chọn, chữ đủ tương phản', () {
        final base = scheme.surface;
        double contrast(bool on, double fade) {
          final c = st.fill(on);
          final bg = Color.alphaBlend(
              c.withValues(alpha: c.a * fade), glass ? base : st.tray);
          final l1 = st.ink(on).computeLuminance() + 0.05;
          final l2 = bg.computeLuminance() + 0.05;
          return l1 > l2 ? l1 / l2 : l2 / l1;
        }

        expect(st.fill(true), isNot(st.fill(false)));
        // Giữa nút (chỗ có chữ) mặt kính còn khoảng một nửa độ đậm.
        expect(contrast(true, glass ? 0.5 : 1), greaterThan(4.5));
        expect(contrast(false, glass ? 0.5 : 1), greaterThan(4.5));
      });
    }
  }
}
