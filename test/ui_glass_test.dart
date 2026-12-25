import 'package:farm_diary/core/theme/app_palette.dart';
import 'package:farm_diary/core/theme/app_theme.dart';
import 'package:farm_diary/core/theme/glass_style.dart';
import 'package:farm_diary/state/settings/app_settings.dart';
import 'package:farm_diary/ui/shell/quick_add.dart';
import 'package:farm_diary/ui/widgets/app_date_picker.dart';
import 'package:farm_diary/ui/widgets/glass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final roles = AppPalette.byId(null);

  Future<DateTime? Function()> open(WidgetTester t, GlassStyle glass,
      {Size size = const Size(360, 780)}) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    DateTime? got;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.dark(roles.dark, glass: glass),
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => got = await showAppDatePicker(
              context: c,
              initialDate: DateTime(2026, 2, 20),
              firstDate: DateTime(2026, 1, 10),
              lastDate: DateTime(2027, 3, 5),
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('mở'));
    await t.pumpAndSettle();
    return () => got;
  }

  for (final on in [true, false]) {
    testWidgets('Lịch chọn ngày (kính: $on): đổi tháng, chọn ngày, xác nhận',
        (t) async {
      final got = await open(t, GlassStyle(on: on));
      expect(find.text('Tháng 2/2026'), findsOneWidget);
      await t.tap(find.byTooltip('Tháng sau'));
      await t.pumpAndSettle();
      expect(find.text('Tháng 3/2026'), findsOneWidget);
      await t.tap(find.text('18'));
      await t.pumpAndSettle();
      await t.tap(find.text('Chọn'));
      await t.pumpAndSettle();
      expect(got(), DateTime(2026, 3, 18));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Lịch: không ra ngoài khoảng cho phép; chọn nhanh tháng / năm',
      (t) async {
    final got = await open(t, const GlassStyle(on: true));
    await t.tap(find.byTooltip('Tháng trước'));
    await t.pumpAndSettle();
    await t.tap(find.text('5').first); // 05/01 trước ngày đầu 10/01
    await t.tap(find.byTooltip('Tháng trước'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.text('Tháng 1/2026'), findsOneWidget);
    await t.tap(find.text('Tháng 1/2026'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Năm sau'));
    await t.pumpAndSettle();
    await t.tap(find.text('Th4')); // sau 05/03/2027: không chọn được
    await t.pumpAndSettle();
    expect(find.text('Năm 2027'), findsOneWidget);
    await t.tap(find.text('Th3'));
    await t.pumpAndSettle();
    expect(find.text('Tháng 3/2027'), findsOneWidget);
    await t.tap(find.text('Chọn'));
    await t.pumpAndSettle();
    expect(got(), DateTime(2026, 2, 20)); // chưa chạm ngày nào hợp lệ
  });

  testWidgets('Lịch vừa màn thấp (điện thoại xoay ngang), Hủy trả về null',
      (t) async {
    final got = await open(t, const GlassStyle(on: true),
        size: const Size(780, 360));
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('Hủy'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hủy'));
    await t.pumpAndSettle();
    expect(got(), isNull);
  });

  test('Phẳng giữ theme cũ; Kính: thẻ, popup trong dần theo Độ trong suốt', () {
    final flat = AppTheme.dark(roles.dark);
    expect(flat.cardTheme.color, roles.dark.content);
    expect(flat.scaffoldBackgroundColor, flat.colorScheme.surface);
    expect(flat.dialogTheme.backgroundColor, isNull);
    ThemeData g(double c) =>
        AppTheme.dark(roles.dark, glass: GlassStyle(on: true, clear: c));
    expect(g(0).cardTheme.color!.a, 1);
    expect(g(0.8).cardTheme.color!.a, lessThan(g(0.3).cardTheme.color!.a));
    expect(g(0.8).dialogTheme.backgroundColor!.a,
        lessThan(g(0.3).dialogTheme.backgroundColor!.a));
    expect(g(0.5).cardTheme.shape, isA<GlassBorder>());
  });

  testWidgets('Đổ bóng: 0 thì hết bóng; vạch sáng mặc định tắt', (t) async {
    const g = GlassStyle(on: true, shadow: 0);
    expect(g.depth, 0);
    expect(g == const GlassStyle(on: true), isFalse);
    expect(const GlassPanel(child: SizedBox()).lamp, isFalse);
  });

  for (final on in [true, false]) {
    testWidgets('Nút + và đổ bóng thanh nổi (kính: $on)', (t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      Future<GlassBorder?> border(double shadow) async {
        await t.pumpWidget(ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: AppTheme.light(roles.light,
                glass: GlassStyle(on: on, shadow: shadow)),
            home: const Center(child: QuickAddButton()),
          ),
        ));
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.add_rounded), findsOneWidget);
        expect(t.getSize(find.byType(QuickAddButton)), const Size(52, 52));
        final pill = find.byType(GlassPill);
        expect(pill, on ? findsOneWidget : findsNothing);
        if (!on) return null;
        final paint = t.widget<CustomPaint>(find
            .descendant(of: pill, matching: find.byType(CustomPaint))
            .first);
        return (paint.foregroundPainter as dynamic).border as GlassBorder;
      }

      final off = await border(0);
      final mid = await border(0.5);
      final full = await border(1);
      if (!on) return;
      expect(off!.depth, 0);
      expect(off.halo, 0);
      expect(mid!.depth, 1);
      expect(mid.halo, greaterThan(0));
      expect(full!.depth, greaterThan(mid.depth));
    });
  }
}
