import 'dart:math' as math;
import 'package:farm_diary/data/system/ota_service.dart';
import 'package:farm_diary/ui/shell/update_dialog.dart';
import 'package:farm_diary/ui/widgets/release_window.dart';
import 'package:farm_diary/state/diary_range.dart';
import 'package:farm_diary/state/diary_view.dart';
import 'package:farm_diary/ui/widgets/app_logo.dart';
import 'dart:async';

import 'package:farm_diary/ui/widgets/float_button.dart';
import 'package:farm_diary/ui/widgets/share_pie.dart';
import 'package:farm_diary/state/inventory/stock_view.dart';
import 'package:farm_diary/ui/details/shift_detail.dart';
import 'package:farm_diary/ui/details/shift_cost.dart';
import 'package:farm_diary/ui/details/detail_parts.dart';
import 'package:farm_diary/domain/services/app_link.dart';
import 'package:farm_diary/domain/services/day.dart';
import 'package:farm_diary/ui/widgets/sync_dot.dart';
import 'package:farm_diary/ui/widgets/function_strip.dart';
import 'package:farm_diary/ui/details/overview_detail.dart';
import 'package:farm_diary/ui/details/day_detail.dart';
import 'package:farm_diary/ui/details/today_stats_detail.dart';
import 'package:farm_diary/ui/pages/overview/overview_kit.dart';
import 'package:farm_diary/ui/widgets/glass.dart';
import 'dart:typed_data';

import 'package:farm_diary/ui/pages/misc/history_page.dart';
import 'package:image/image.dart' as img;
import 'package:farm_diary/domain/models/item_image.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:farm_diary/ui/forms/photo_save.dart';
import 'package:farm_diary/ui/forms/export_dialog.dart';
import 'package:farm_diary/domain/models/report_doc.dart';
import 'package:farm_diary/ui/pages/library/photo_viewer.dart';
import 'package:farm_diary/ui/pages/misc/guide_page.dart';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:farm_diary/app.dart';
import 'package:farm_diary/core/format/vn_format.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/recipe_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:farm_diary/ui/widgets/pill_segmented.dart';
import 'package:farm_diary/ui/widgets/app_date_picker.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/state/data_providers.dart';
import 'package:farm_diary/state/db_providers.dart';
import 'package:farm_diary/core/theme/app_palette.dart';
import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:farm_diary/data/system/notification_port.dart';
import 'package:farm_diary/state/settings/settings_layout.dart';
import 'package:farm_diary/state/sync_state.dart';
import 'package:farm_diary/state/today_data.dart';
import 'package:farm_diary/ui/pages/settings/settings_page.dart';
import 'package:farm_diary/ui/shell/app_shell.dart';
import 'package:farm_diary/domain/services/shift_weather.dart';
import 'package:farm_diary/domain/services/work_type_config.dart';
import 'package:farm_diary/state/day_reminder_scheduler.dart';
import 'package:farm_diary/state/navigation/bars_visibility.dart';
import 'package:farm_diary/state/app_lock.dart';
import 'package:farm_diary/state/update_state.dart';
import 'package:farm_diary/ui/shell/old_app_bar.dart';
import 'package:farm_diary/core/i18n/i18n.dart';
import 'package:farm_diary/ui/onboarding/onboarding_page.dart';
import 'package:farm_diary/domain/services/money_rules.dart' show MoneyPeriodKind;
import 'package:farm_diary/state/money_period.dart';
import 'package:farm_diary/ui/pages/money/period_bar.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/state/navigation/app_tab.dart';
import 'package:farm_diary/state/navigation/detail_state.dart';
import 'package:farm_diary/state/navigation/nav_controller.dart';
import 'package:farm_diary/ui/widgets/keyboard_guard.dart';
import 'package:farm_diary/ui/widgets/choice.dart';
import 'package:farm_diary/state/settings/app_settings.dart';
import 'package:farm_diary/ui/pages/diary/diary_page.dart';
import 'package:farm_diary/ui/pages/inventory/inventory_page.dart';
import 'package:farm_diary/ui/pages/money/money_page.dart';
import 'package:farm_diary/state/navigation/sub_tab_request.dart';
import 'package:farm_diary/ui/pages/stats/stats_page.dart';
import 'package:farm_diary/ui/pages/overview/overview_page.dart';
import 'package:farm_diary/state/layout/overview_layout.dart';
import 'package:farm_diary/state/layout/dash_layout.dart' show layoutEditingProvider;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:farm_diary/ui/forms/shift_form.dart';
import 'package:farm_diary/ui/shell/day_reminder.dart';
import 'package:farm_diary/ui/shell/home_widget_host.dart';
import 'package:farm_diary/ui/shell/donate.dart';
import 'package:farm_diary/ui/shell/pill_nav_bar.dart';
import 'package:farm_diary/ui/shell/quick_add.dart';
import 'package:farm_diary/ui/shell/side_rail.dart';
import 'package:farm_diary/ui/shell/splash.dart';
import 'package:farm_diary/ui/shell/today_icon.dart';
import 'package:farm_diary/ui/widgets/common.dart';
import 'package:farm_diary/ui/widgets/shift_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:farm_diary/ui/widgets/water_reminder_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/pdf_text.dart';

void main() {
  setUpAll(() => initializeDateFormatting('vi'));

  group('VnFormat', () {
    test('tiền có dấu chấm nghìn và hậu tố đ', () {
      expect(VnFormat.money(1234567), '1.234.567 đ');
      expect(VnFormat.money(0), '0 đ');
    });
    test('tiền rút gọn', () {
      expect(VnFormat.moneyCompact(400000), '400k đ');
      expect(VnFormat.moneyCompact(1300000), '1,3tr đ');
      expect(VnFormat.moneyCompact(1200000000), '1,2 tỷ đ');
    });

    test('ngày dd/MM/yyyy và thứ', () {
      final d = DateTime(2026, 11, 26); // Thứ Năm
      expect(VnFormat.date(d), '26/11/2026');
      expect(VnFormat.weekdayShort(d), 'T5');
      expect(VnFormat.startOfWeek(d), DateTime(2026, 11, 23));
    });

    test('đọc ô nhập tiền', () {
      expect(VnFormat.parseMoney('1.250.000 đ'), 1250000);
      expect(VnFormat.parseMoney(''), isNull);
    });
  });

  // Widget test chạy trong vùng thời gian GIẢ. SQLite bộ nhớ chạy đồng bộ,
  // nên mọi Future của Drift tạo trong vùng giả và hoàn tất khi pump —
  // KHÔNG dùng runAsync cho thao tác DB (sẽ kẹt khóa nội bộ của Drift).
  group('App với Drift (SQLite trong bộ nhớ)', () {
    late AppDatabase db;

    Future<void> pumpApp(WidgetTester tester,
        {Map<String, Object> initialPrefs = const {},
        bool onboarding = false,
        bool notifications = false,
        bool splash = false,
        bool settled = true,
        List<Override> extraOverrides = const []}) async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ));
      SharedPreferences.setMockInitialValues(initialPrefs);
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          dayReminderEnabledProvider.overrideWithValue(false),
          homeWidgetEnabledProvider.overrideWithValue(false),
          donatePromptEnabledProvider.overrideWithValue(false),
          keyboardGuardEnabledProvider.overrideWithValue(false),
          systemNotificationsEnabledProvider.overrideWithValue(notifications),
          otaAutoCheckProvider.overrideWithValue(false),
          onboardingAutoProvider.overrideWithValue(onboarding),
          splashEnabledProvider.overrideWithValue(splash),
          systemLanguageProvider.overrideWithValue('vi'),
          startTabProvider.overrideWithValue(AppTab.values[(initialPrefs['ui.view.tab'] as int?) ?? 0]),
          ...extraOverrides,
        ],
        child: const FarmDiaryApp(),
      ));
      if (settled) await settle(tester);
    }

    /// Gỡ cây widget (hủy stream, hẹn giờ 23h) rồi đóng DB.
    Future<void> teardown(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await drive(tester, db.close());
    }

    for (final (w, h) in const [
      (360.0, 740.0), (412.0, 915.0), (800.0, 1280.0), (1280.0, 800.0), (1920.0, 1080.0),
    ]) {
      testWidgets('Bản cũ bị khóa: dải Cập nhật và form không lưu ${w.toInt()}',
          (tester) async {
        tester.view.physicalSize = Size(w, h);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 30);
        addTearDown(tester.view.reset);
        await pumpApp(tester, initialPrefs: {
          AppLock.kServer: 88,
          if (w == 412 || w == 1920) 'settings.themeMode': ThemeMode.dark.index,
        }, extraOverrides: [
          appGateProvider.overrideWithValue(const AppGate(build: 87)),
          appBuildProvider.overrideWith((ref) async => const AppBuild('2.35.0', 85)),
          releaseCheckerProvider.overrideWithValue(_FakeRelease()),
        ]);
        expect(tester.takeException(), isNull);
        final bar = find.text('Bản cũ, chỉ xem được');
        expect(tester.getRect(bar).top, greaterThanOrEqualTo(30));
        // Khung app nằm dưới dải, không chừa thanh trạng thái hai lần.
        final shell = tester.element(find.byType(AppShell));
        expect(tester.getRect(find.byType(AppShell)).top, greaterThan(60));
        expect(MediaQuery.paddingOf(shell).top, 0);
        // Ghi trực tiếp: bị chặn, hiện nhắc.
        final c = ProviderScope.containerOf(shell);
        Object? err;
        await drive(tester, c.read(shiftRepositoryProvider)
            .create(ShiftInput(workTypes: const [], title: 'X', date: DateTime(2026, 12)))
            .then<void>((_) {}, onError: (Object e) => err = e));
        await settle(tester);
        expect(err, isA<OldAppWriteException>());
        expect(find.text('Đã có bản mới, cập nhật ứng dụng để ghi tiếp.'), findsOneWidget);
        // Form: nút Lưu thành nút cập nhật.
        unawaited(showShiftForm(shell));
        await settle(tester);
        expect(find.text('Cập nhật để lưu'), findsOneWidget);
        await tester.tap(find.text('Cập nhật để lưu'));
        await settle(tester);
        expect(find.byType(ReleaseLayout), findsOneWidget);
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.byType(ReleaseLayout))).pop();
        await settle(tester);
        await teardown(tester);
      });
    }

    testWidgets('Bản mới nhất: không có dải, khung app giữ nguyên', (tester) async {
      await pumpApp(tester, initialPrefs: {AppLock.kServer: 88}, extraOverrides: [
        appGateProvider.overrideWithValue(const AppGate(build: 88)),
      ]);
      expect(tester.getRect(find.byType(AppShell)).top, 0);
      expect(find.descendant(of: find.byType(OldAppBar), matching: find.byIcon(Icons.lock_outline)), findsNothing);
      await teardown(tester);
    });

    testWidgets('Ngôn ngữ: tiếng Anh theo cài đặt, đổi ngay trong Cài đặt',
        (tester) async {
      await pumpApp(tester, initialPrefs: {'ui.lang': 'en'});
      expect(I18n.lang, AppLang.en);
      expect(find.text('Diary'), findsWidgets);
      await tester.tap(find.text('Settings').first);
      await settle(tester);
      expect(find.text('Appearance'), findsWidgets);
      expect(find.text('Language'), findsWidgets);
      await tester.tap(find.text('Tiếng Việt').first);
      await settle(tester);
      expect(I18n.lang, AppLang.vi);
      expect(find.text('Giao diện'), findsWidgets);
      await teardown(tester);
    });
    testWidgets('Hướng dẫn lần đầu: tự mở, chọn nối Google Sheets đi qua các bước',
        (tester) async {
      await pumpApp(tester, onboarding: true);
      expect(find.text('Chào mừng đến với Farm Diary'), findsOneWidget);
      await tester.tap(find.text('Bắt đầu'));
      await settle(tester);
      expect(find.text('Bạn muốn dùng thế nào?'), findsOneWidget);
      await tester.tap(find.text('Kết nối Google Sheets'));
      await settle(tester);
      expect(find.text('Chuẩn bị'), findsOneWidget);
      for (final t in [
        'Bước 1/4 · Tạo dự án',
        'Bước 2/4 · Chạy cài đặt',
        'Bước 3/4 · Phát hành',
        'Bước 4/4 · Nhập vào app',
      ]) {
        await tester.tap(find.text('Tiếp tục'));
        await settle(tester);
        expect(find.text(t), findsOneWidget);
      }
      await tester.tap(find.text('Bỏ qua'));
      await tester.pumpAndSettle();
      expect(find.text('Bước 4/4 · Nhập vào app'), findsNothing);
      await teardown(tester);
    });
    testWidgets('Cẩm nang: nạp mẫu lần đầu, đủ 6 giai đoạn, thêm được mục',
        (tester) async {
      await pumpApp(tester, initialPrefs: const {'ui.tools.shown': 'guide,recipes'});
      await tester.tap(find.byTooltip('Cẩm nang').first);
      await settle(tester);
      final guideScroll = find
          .descendant(of: find.byType(GuidePage), matching: find.byType(Scrollable))
          .first;
      // Danh sách dựng lười: cuộn tới khi từng giai đoạn xuất hiện.
      for (final s in GrowthStage.values) {
        for (var i = 0;
            i < 12 && find.textContaining(s.label).evaluate().isEmpty;
            i++) {
          await tester.drag(guideScroll, const Offset(0, -250));
          await tester.pump();
        }
        expect(find.textContaining(s.label), findsWidgets);
      }
      await tester.drag(guideScroll, const Offset(0, 5000));
      await settle(tester);      expect(find.text('Tổng quan'), findsWidgets);
      await tester.tap(find.byTooltip('Thêm mục'));
      await settle(tester);
      expect(find.text('Thêm mục cẩm nang'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Việc cần làm'),
          'Việc thử');
      await tester.tap(find.text('Lưu'));
      await settle(tester);
      expect(find.text('Thêm mục cẩm nang'), findsNothing);
      final rows = await drive(tester, db.select(db.stageGuides).get());
      expect(rows.any((r) => r.task == 'Việc thử'), isTrue);
      await tester.tap(find.byType(BackButton).last);
      await settle(tester);
      await teardown(tester);
    });

    testWidgets('CSDL trống: gợi ý nạp mẫu, chuyển tab', (tester) async {
      await pumpApp(tester);
      expect(find.text('Chưa có dữ liệu'), findsOneWidget);

      // Viewport test mặc định 800×600 → bố cục màn rộng (cột trái).
      await tester.tap(find.text('Kho').first);
      await settle(tester);
      expect(find.text('Phân thuốc'), findsWidgets);
      expect(find.byType(PageView), findsOneWidget);
      await teardown(tester);
    });

    Finder inRail(Finder f) =>
        find.descendant(of: find.byType(SideRail), matching: f);

    Future<void> sized(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    for (final (name, size) in [
      ('720×521 (thấp nhất)', const Size(720, 521)),
      ('Tab S9 dọc 800×1280', const Size(800, 1280)),
      ('1280×800', const Size(1280, 800)),
      ('1920×955', const Size(1920, 955)),
    ]) {
      testWidgets('cụm điều hướng $name: công cụ → 4 tab → nút +',
          (tester) async {
        await sized(tester, size);
        await pumpApp(tester, initialPrefs: const {'ui.iconStrip': true});
        final portrait = size.height > size.width;
        expect(tester.getSize(find.byType(SideRail)).width, SideRail.width);
        final tools = inRail(find.byIcon(Icons.settings_outlined));
        // Hết chỗ thì công cụ thu vào nút ba chấm trên đầu thanh.
        final toolY = tester
            .getCenter(tools.evaluate().isEmpty
                ? inRail(find.byTooltip('Công cụ'))
                : tools)
            .dy;
        if (size.height > 900) expect(tools, findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(find.byType(FunctionStrip), findsNothing);
        if (!portrait) {
          await tester.tap(inRail(find.text('Nhật ký')));
          await settle(tester);
          // Nút chức năng nằm giữa công cụ và điều hướng, có tên.
          final y = tester.getCenter(inRail(find.text('Tuần'))).dy;
          expect(y, greaterThan(tester.getCenter(inRail(find.byType(SyncDot))).dy));
          expect(y,
              lessThan(tester.getCenter(inRail(find.text('Tổng quan'))).dy));
          expect(find.byType(FunctionStrip), findsNothing);
          // 4 tab + đổi cạnh + nút Thêm chiếm 45–60% ở mọi trang.
          for (final t in ['Nhật ký', 'Kho', 'Thống kê', 'Tổng quan']) {
            await tester.tap(inRail(find.text(t)));
            await settle(tester);
            final bar = tester.getRect(find
                .descendant(
                    of: find.byType(SideRail), matching: find.byType(GlassPill))
                .first);
            final bottom = tester.getRect(find.byType(QuickAddButton)).bottom;
            final label = tester.getRect(inRail(find.text('Tổng quan')));
            final step =
                tester.getRect(inRail(find.text('Nhật ký'))).top - label.top;
            final top = label.center.dy - step / 2 - 14;
            final share = (bottom - top) / (bar.height - 14);
            expect(share, inInclusiveRange(0.43, 0.62), reason: t);
            expect(tester.takeException(), isNull, reason: t);
          }
        }
        // Màn dọc: tab chỉ còn icon (có tooltip).
        final tabY = tester
            .getCenter(portrait
                ? inRail(find.byTooltip('Tổng quan'))
                : inRail(find.text('Tổng quan')))
            .dy;
        final addY = tester.getCenter(find.byType(QuickAddButton)).dy;
        expect(toolY < tabY && tabY < addY, isTrue);
        // Nằm cạnh trái.
        expect(tester.getTopLeft(find.byType(SideRail)).dx, 0);        await teardown(tester);
      });
    }

    testWidgets('đổi cụm điều hướng Trái ↔ Phải, lưu ui.navSide',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      await tester.tap(inRail(find.byIcon(Icons.swap_horiz_rounded)));
      await settle(tester);
      expect(tester.getTopRight(find.byType(SideRail)).dx, 1280);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ui.navSide'), 'right');
      final row = await drive(
          tester,
          (db.select(db.settings)..where((s) => s.id.equals('ui.navSide')))
              .getSingle());
      expect(row.value, '"right"');
      // Khóa ui.* không vào hàng đợi đồng bộ.
      expect(await drive(tester, db.select(db.outbox).get()), isEmpty);

      await tester.tap(inRail(find.byIcon(Icons.swap_horiz_rounded)));
      await settle(tester);
      expect(tester.getTopLeft(find.byType(SideRail)).dx, 0);
      await teardown(tester);
    });

    testWidgets('điện thoại 412×915: không có cụm dọc, thanh pill dưới',
        (tester) async {
      await sized(tester, const Size(412, 915));
      await pumpApp(tester);
      expect(find.byType(SideRail), findsNothing);
      expect(find.byType(PillNavBar), findsOneWidget);
      await teardown(tester);
    });

    Future<void> seed(WidgetTester tester) async {
      final container = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      await drive(tester, container.read(demoSeederProvider).run());
      await settle(tester);
    }

    Future<void> goTab(WidgetTester tester, String label) async {
      // Màn dọc (rail thu gọn) chỉ có icon + tooltip.
      final byText = inRail(find.text(label));
      await tester.tap(byText.evaluate().isNotEmpty
          ? byText
          : inRail(find.byTooltip(label)));
      await settle(tester);
    }

    testWidgets('Master–Detail 1280×800: mở ca ở khung phải, Esc đóng',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      await seed(tester);
      await goTab(tester, 'Nhật ký');
      const hint = 'Chọn một ca để xem chi tiết và đổi trạng thái.';
      // Như các trang khác: khung phải ẩn (rộng 0) cho tới khi chạm một ca.
      final tile = find
          .descendant(
              of: find.byType(DiaryPage), matching: find.byType(ShiftTile))
          .first;
      await tester.tap(tile);
      await settle(tester);
      expect(find.byTooltip('Menu'), findsOneWidget);
      expect(find.byTooltip('Lưu'), findsNothing); // chỉ hiện khi có thay đổi
      expect(find.byTooltip('Đóng (không lưu)'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(hint), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.byTooltip('Menu'), findsNothing);
      await teardown(tester);
    });

    testWidgets('Tổng quan 1280: đáy lưới ngang thanh điều hướng, chạm widget mở khung phải, nút sửa trên thanh điều hướng',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      await seed(tester);
      final pill = tester.getRect(
          find.descendant(of: find.byType(SideRail), matching: find.byType(GlassPill)).first);
      double low() => find
          .byType(OvCard)
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)).bottom)
          .reduce((a, b) => a > b ? a : b);
      expect(low(), closeTo(pill.bottom, 1));
      // Không còn thanh Kỳ chung.
      expect(find.byTooltip('Kỳ trước'), findsNothing);

      await tester.tap(find.byIcon(Icons.inventory_2_outlined).last);
      await settle(tester);
      expect(find.byType(OverviewDetail), findsOneWidget);
      expect(find.byTooltip('Đóng (Esc)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await tester.tap(find.byIcon(Icons.payments_outlined).first);
      await settle(tester);
      expect(find.byType(CostStatsDetail), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);

      await tester.longPress(find.byIcon(Icons.payments_outlined).first);
      await settle(tester);
      expect(inRail(find.text('Thêm widget')), findsOneWidget);
      expect(tester.getRect(find.text('Xong')).bottom,
          lessThan(tester.getRect(inRail(find.byType(SyncDot))).top));
      await tester.tap(find.text('Thêm widget'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomSheet).evaluate().length +
          find.byType(Dialog).evaluate().length, greaterThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await tester.tap(find.text('Xong'));
      await settle(tester);
      expect(find.text('Thêm widget'), findsNothing);
      await teardown(tester);
    });

    for (final pos in ['bottom', 'top']) {
      testWidgets('Nút nổi 1280 (thanh $pos): cuộn xuống ẩn, cuộn lên / cuối trang hiện, không đè ca cuối',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.tabBarPos': pos});
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        final repo = c.read(shiftRepositoryProvider);
        for (var i = 0; i < 80; i++) {
          await drive(
              tester,
              repo.create(ShiftInput(
                  workTypes: const [WorkType.tuoi],
                  date: DateTime.now(),
                  status: ShiftStatus.planned)));
        }
        await goTab(tester, 'Nhật ký');
        await tester.tap(find.text('Ca làm').first);
        await settle(tester);
        final row = find.byType(FloatRow);
        final top = find.byKey(const ValueKey('float-top'));
        bool shown() =>
            tester
                .widget<AnimatedOpacity>(find
                    .ancestor(of: row, matching: find.byType(AnimatedOpacity))
                    .first)
                .opacity ==
            1;
        final list = find
            .ancestor(of: find.byType(ShiftTile).first, matching: find.byType(Scrollable))
            .first;
        expect(shown(), isTrue);
        await tester.drag(list, const Offset(0, -200));
        await settle(tester);
        expect(shown(), isFalse);
        await tester.drag(list, const Offset(0, 100));
        await settle(tester);
        expect(shown(), isTrue);
        for (var i = 0; i < 4; i++) {
          await tester.drag(list, const Offset(0, -3000));
          await settle(tester);
        }
        expect(shown(), isTrue);
        final bar = tester.getRect(row), up = tester.getRect(top);
        expect(bar.overlaps(up), isFalse);
        expect(up.bottom, closeTo(bar.bottom, 1));
        for (final t in find.byType(ShiftTile).evaluate()) {
          final r = tester.getRect(find.byWidget(t.widget));
          expect(r.bottom, lessThanOrEqualTo(bar.top));
        }
        await tester.tap(top);
        await settle(tester);
        expect(tester.state<ScrollableState>(list).position.pixels, 0);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
    }

    testWidgets('Nhật ký 1280: Tuần xếp ngày dọc, 3 nút nổi một hàng góc dưới; Tháng giữ danh sách ca',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester, initialPrefs: const {'ui.iconStrip': true});
      await seed(tester);
      await goTab(tester, 'Nhật ký');
      final pill = tester.getRect(
          find.descendant(of: find.byType(SideRail), matching: find.byType(GlassPill)).first);
      for (final t in ['Cập nhật ca hôm nay', 'Ẩn ngày không có ca']) {
        final r = tester.getRect(find.byTooltip(t));
        expect(r.left, greaterThan(SideRail.width));
        expect(r.bottom, closeTo(784, 1));
      }
      // Các ngày cùng một cột bên trái.
      final adds = find.byIcon(Icons.add_rounded);
      expect(tester.takeException(), isNull);
      expect(adds, findsWidgets);

      await tester.tap(find.byTooltip('Tháng').first);
      await settle(tester);
      final cal = tester.getRect(find
          .descendant(of: find.byType(DiaryPage), matching: find.byType(GlassPanel))
          .first);
      expect(cal.bottom, closeTo(pill.bottom, 1.5));
      await tester.tap(find
          .descendant(
              of: find.byType(DiaryPage),
              matching: find.text('${DateTime.now().day}'))
          .first);
      await settle(tester);
      expect(find.byType(DayShiftsPane), findsOneWidget);
      final tiles = find.descendant(
          of: find.byType(DayShiftsPane), matching: find.byType(ShiftTile));
      expect(tiles, findsWidgets);
      await tester.tap(tiles.first);
      await settle(tester);
      expect(find.byTooltip('Đóng (không lưu)'), findsOneWidget);
      expect(tiles, findsWidgets); // danh sách ca trong ngày vẫn còn
      // Sang trang khác: nút nổi của chi tiết ca ẩn, quay lại thì hiện.
      await goTab(tester, 'Kho');
      expect(find.byTooltip('Đóng (không lưu)'), findsNothing);
      await goTab(tester, 'Nhật ký');
      expect(find.byTooltip('Đóng (không lưu)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await teardown(tester);
    });

    testWidgets('màn dọc 800×1280: cột nút nằm trên thanh điều hướng, xoay ngang không hiện hai cột',
        (tester) async {
      await sized(tester, const Size(800, 1280));
      await pumpApp(tester, initialPrefs: const {'ui.iconStrip': true});
      await seed(tester);
      final strip = find.byType(FunctionStrip);
      void above() {
        expect(strip, findsOneWidget);
        final r = tester.getRect(strip);
        expect(r.right, lessThanOrEqualTo(SideRail.width));
        final nav = tester.getRect(inRail(find.byType(SyncDot)));
        expect(r.bottom, lessThan(nav.top));
      }

      expect(strip, findsNothing); // Tổng quan không có nút chức năng
      await goTab(tester, 'Kho');
      above();
      expect(find.byTooltip('Kỳ trước'), findsNothing);
      // Không còn tiêu đề trang.
      expect(find.text('Kho'), findsNothing);

      tester.view.physicalSize = const Size(1280, 800);
      await settle(tester);
      expect(strip, findsNothing);
      expect(inRail(find.text('Tất cả')), findsOneWidget);
      // Nút đồng bộ ở đầu thanh điều hướng, trên các công cụ.
      expect(
          tester.getCenter(inRail(find.byType(SyncDot))).dy,
          lessThan(tester
              .getCenter(inRail(find.text('Tất cả')))
              .dy));
      // Bật Ô tổng hợp: các nút lọc mức tồn ẩn khỏi thanh điều hướng.
      final cc = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      cc.read(stockViewProvider.notifier).setShowTiles(true);
      await settle(tester);
      for (final t in ['Tất cả', 'Còn', 'Sắp hết', 'Đã hết']) {
        expect(inRail(find.text(t)), findsNothing);
      }
      // Bảng, Xem & xếp nổi cạnh nút Tìm kiếm.
      expect(inRail(find.text('Xem & xếp')), findsNothing);
      final fy = tester.getCenter(find.byTooltip('Tìm mặt hàng'));
      for (final t in ['Xem dạng bảng', 'Xem & xếp']) {
        final p = tester.getCenter(find.byTooltip(t));
        expect(p.dy, closeTo(fy.dy, 1));
        expect(p.dx, greaterThan(fy.dx));
      }
      goToSubTab(cc.read, AppTab.inventory, InventorySub.library);
      await settle(tester);
      expect(find.byTooltip('Tìm mặt hàng'), findsNothing);
      expect(tester.getCenter(find.byTooltip('Nhãn, bộ nhớ ảnh')).dy, closeTo(fy.dy, 1));
      expect(inRail(find.text('Thư viện')), findsOneWidget);
      expect(inRail(find.text('Nhãn')), findsNothing);
      goToSubTab(cc.read, AppTab.inventory, InventorySub.pesticide);
      await settle(tester);
      cc.read(stockViewProvider.notifier).setShowTiles(false);
      await settle(tester);
      tester.view.physicalSize = const Size(800, 1280);
      await settle(tester);
      above();
      expect(tester.takeException(), isNull);
      await teardown(tester);
    });

    for (final size in [const Size(1280, 800), const Size(390, 844)]) {
      testWidgets(
          'chi tiết ca ${size.width.toInt()}: Chi phí ca, Công mở danh sách, Tổng sang Tổng kết ngày',
          (tester) async {
        await sized(tester, size);
        await pumpApp(tester);
        await seed(tester);
        final c = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        final shift = c
            .read(shiftsProvider)
            .firstWhere((s) => s.materialCost > 0 && s.laborCost > 0);
        final ctx = tester.element(find.byType(Scaffold).first);
        showModalBottomSheet<void>(
          context: ctx,
          isScrollControlled: true,
          builder: (_) => ShiftDetail(
              shiftId: shift.id, inSheet: true, onClose: () {}),
        );
        await settle(tester);
        final n = find.byType(DetailHeader).evaluate().length;
        for (final (tap, title) in [
          ('Chi phí ca', 'Phân thuốc / vật tư'),
          ('Công', 'Nhân công'),
        ]) {
          await tester.tap(find.descendant(
              of: find.byType(ShiftCostStats), matching: find.text(tap)));
          await settle(tester);
          expect(find.byType(DetailHeader).evaluate().length, n + 1);
          expect(find.text(title), findsNWidgets(2));
          Navigator.of(tester.element(find.text(title).last)).pop();
          await settle(tester);
        }
        await tester.tap(find.descendant(
            of: find.byType(ShiftCostStats), matching: find.text('Tổng')));
        await settle(tester);
        expect(find.byType(ShiftDetail), findsNothing);
        final p = c.read(moneyPeriodProvider);
        expect(p.kind, MoneyPeriodKind.day);
        expect(c.read(moneySpanProvider).from, Day.of(shift.date));
        expect(c.read(moneySpanProvider).to, Day.of(shift.date));
        expect(find.textContaining('Tổng kết · '), findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
    }

    testWidgets('điện thoại xoay ngang 800×360: hai cột nút, các trang không tràn',
        (tester) async {
      await sized(tester, const Size(800, 360));
      await pumpApp(tester);
      await seed(tester);
      expect(find.byType(SideRail), findsNWidgets(2));
      for (final label in ['Tổng quan', 'Nhật ký', 'Kho', 'Thống kê']) {
        await goTab(tester, label);
        expect(tester.takeException(), isNull, reason: label);
      }
      await teardown(tester);
    });

    testWidgets('xoay ngang 800×360: popup công cụ gọn, xoay dọc vẫn dùng được',
        (tester) async {
      await sized(tester, const Size(800, 360));
      await pumpApp(tester, initialPrefs: const {'ui.tools.shown': 'guide,recipes'});
      await tester.tap(find.byTooltip('Cài đặt').first);
      await settle(tester);
      expect(find.byTooltip('Về màn hình ứng dụng'), findsOneWidget);
      expect(find.byTooltip('Tìm cài đặt'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Công thức').last);
      await settle(tester);
      expect(find.byTooltip('Tìm cài đặt'), findsNothing);
      expect(tester.takeException(), isNull);
      // Xoay dọc: popup vẫn mở (thanh chọn icon nằm dưới), không lỗi.
      tester.view.physicalSize = const Size(360, 800);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await teardown(tester);
    });
    for (final size in const [Size(800, 600), Size(1024, 700), Size(1280, 720)]) {
      testWidgets('màn ngang thấp ${size.width.toInt()}×${size.height.toInt()}: cột điều hướng 6 tab không tràn',
          (tester) async {
        await sized(tester, size);
        await pumpApp(tester);
        await settle(tester);
        expect(tester.takeException(), isNull);
        await goTab(tester, 'Thống kê');
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
    }
    testWidgets('màn dọc 800×1280: các trang không tràn', (tester) async {
      await sized(tester, const Size(800, 1280));
      await pumpApp(tester);
      await seed(tester);
      for (final label in ['Tổng quan', 'Nhật ký', 'Kho', 'Thống kê']) {
        await goTab(tester, label);
        expect(tester.takeException(), isNull, reason: label);
      }
      await teardown(tester);
    });
    testWidgets('Master–Detail: Kho → lịch sử phiếu; Tiền → công nợ',
        (tester) async {
      await sized(tester, const Size(1920, 955));
      await pumpApp(tester);
      await seed(tester);
      await goTab(tester, 'Kho');
      await tester.tap(find.descendant(
          of: find.byType(InventoryPage), matching: find.text('Abamectin')));
      await settle(tester);
      expect(find.text('Lịch sử phiếu'), findsOneWidget);
      expect(find.text('Giá BQ'), findsOneWidget);

      await goTab(tester, 'Thống kê');
        await tester.tap(find.descendant(
            of: find.byType(PillSegmented), matching: find.text('Tiền')).first);
        await settle(tester);
      final worker = find
          .descendant(of: find.byType(MoneyView), matching: find.byType(Card))
          .first;
      await tester.tap(worker);
      await settle(tester);
      expect(find.text('Các ngày công'), findsOneWidget);

      // Đổi trang rồi quay lại: khung chi tiết vẫn còn mở.
      await goTab(tester, 'Kho');
      expect(find.text('Lịch sử phiếu'), findsOneWidget);
      await teardown(tester);
    });

    for (final (w, h) in const [(360.0, 780.0), (892.0, 412.0), (800.0, 1280.0), (1920.0, 1080.0)]) {
      testWidgets('cửa sổ cập nhật ${w.toInt()}×${h.toInt()}: kín chiều cao, nút luôn thấy',
          (tester) async {
        await sized(tester, Size(w, h));
        tester.view.padding = FakeViewPadding(top: 30 * tester.view.devicePixelRatio);
        addTearDown(tester.view.resetPadding);
        await pumpApp(tester, extraOverrides: [
          appBuildProvider.overrideWith((ref) async => const AppBuild('2.35.0', 85)),
          releaseCheckerProvider.overrideWithValue(_FakeRelease()),
        ]);
        final ctx = tester.element(find.byType(AppShell));
        final c = ProviderScope.containerOf(ctx);
        await drive(tester, c.read(updateControllerProvider.notifier).check());
        unawaited(showUpdateDialog(ctx));
        await settle(tester);
        final box = tester.getRect(find.byType(ReleaseLayout));
        final wide = w >= 600 && h >= 600;
        // Thanh trạng thái 30: màn lớn vẫn sát cạnh, điện thoại thì né ra.
        expect(box.top, wide ? 0 : 34);
        expect(box.bottom, wide ? h : h - 12);
        expect(box.width, wide ? math.min(960, w - 48) : w - 24);
        // Màn lớn: vòng tròn và tiêu đề bên trái, nội dung bên phải.
        final name = tester.getRect(find.text('Có gì mới trong 2.36.0'));
        final list = tester.getRect(find.descendant(
            of: find.byType(ReleaseLayout), matching: find.byType(ListView)));
        if (wide) {
          expect(name.right, lessThanOrEqualTo(list.left));
        } else {
          expect(name.bottom, lessThanOrEqualTo(list.top));
        }
        expect(box.center.dx, w / 2);
        expect(find.text('Có gì mới trong 2.36.0'), findsOneWidget);
        expect(find.text('Đang dùng 2.35.0 · 82 MB'), findsOneWidget);
        expect(find.text('Tổng quan'), findsWidgets);
        for (final b in ['Để sau', 'Cập nhật']) {
          final r = tester.getRect(find.text(b).last);
          expect(box.contains(r.topLeft) && box.contains(r.bottomRight), isTrue);
        }
        await tester.tap(find.text('Để sau'));
        await settle(tester);
        expect(find.byType(ReleaseLayout), findsNothing);
        await teardown(tester);
      });
    }

    for (final (name, prefs, shown) in const [
      ('đã dùng bản 85', {'sys.lastSeenBuild': 85, 'sys.onboarded': true}, true),
      ('web cũ chưa ghi bản đã xem', {'sys.onboarded': true}, true),
      ('đã xem bản này', {'sys.lastSeenBuild': 86, 'sys.onboarded': true}, false),
      ('người mới', <String, Object>{}, false),
    ]) {
      testWidgets('web tự hiện Có gì mới một lần: $name', (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: prefs, extraOverrides: [
          appBuildProvider.overrideWith((ref) async => const AppBuild('2.36.0', 86)),
          whatsNewEnabledProvider.overrideWithValue(true),
        ]);
        await tester.pump(const Duration(milliseconds: 1300));
        await settle(tester);
        expect(find.byType(ReleaseLayout), shown ? findsOneWidget : findsNothing);
        final c = ProviderScope.containerOf(tester.element(find.byType(AppShell)));
        expect(c.read(sharedPreferencesProvider).getInt('sys.lastSeenBuild'), 86);
        if (shown) {
          expect(find.text('Cập nhật'), findsNothing);
          await tester.tap(find.text('Đã hiểu'));
          await settle(tester);
          expect(find.byType(ReleaseLayout), findsNothing);
        }
        await teardown(tester);
      });
    }

    testWidgets('cửa sổ cập nhật: nhiều thay đổi thì phần đầu nhỏ lại, ít thì to',
        (tester) async {
      await sized(tester, const Size(412, 892));
      Future<(double, double)> head(int lines) async {
        await tester.pumpWidget(MaterialApp(
          home: Material(
            child: ReleaseLayout(
              version: '2.36.0',
              title: 'Có gì mới trong 2.36.0',
              subtitle: 'Đang dùng 2.35.0',
              sections: [
                (title: '', lines: [for (var i = 0; i < lines; i++) 'Mục $i: nội dung thay đổi số $i']),
              ],
              footer: const SizedBox(height: 52),
            ),
          ),
        ));
        final list = find.byType(ListView);
        final pos = tester
            .state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)))
            .position;
        return (tester.getTopLeft(list).dy, pos.maxScrollExtent);
      }

      final (few, s1) = await head(2);
      final (mid, s2) = await head(6);
      final (many, s3) = await head(20);
      expect(few, greaterThan(270));
      expect(many, lessThan(160)); // phông test rộng, tiêu đề xuống 2 dòng
      expect(mid, inExclusiveRange(many, few));
      // Còn co được thì vừa khít, chưa phải cuộn.
      expect([s1, s2], everyElement(0));
      expect(s3, greaterThan(0));
    });

    testWidgets('màn hình khởi động: logo trước, tên sau, 1 giây rồi vào app',
        (tester) async {
      await sized(tester, const Size(412, 900));
      await pumpApp(tester, splash: true, settled: false);
      final logo = find.descendant(
          of: find.byType(SplashView), matching: find.byType(AppLogoView));
      expect(logo, findsOneWidget);
      Future<void> run(int ms) async {
        for (var i = 0; i < ms; i += 10) {
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      await tester.pump();
      // Một khung hình treo 2 giây không làm mất chuyển động.
      await tester.pump(const Duration(seconds: 2));
      expect(tester.getCenter(logo).dx, moreOrLessEquals(206, epsilon: 2));
      await run(320);
      expect(tester.getCenter(logo).dx, moreOrLessEquals(206, epsilon: 2));
      expect(find.byType(OverviewPage), findsNothing);
      await run(440);
      final name = find.descendant(
          of: find.byType(SplashView), matching: find.text('Farm Diary'));
      expect(tester.getCenter(logo).dx, lessThan(150));
      expect(tester.getRect(name).left, greaterThan(tester.getRect(logo).right));
      expect(tester.getCenter(name).dy,
          moreOrLessEquals(tester.getCenter(logo).dy, epsilon: 1));
      await run(250);
      expect(find.byType(SplashView), findsNothing);
      expect(find.byType(OverviewPage), findsOneWidget);
      await teardown(tester);
    });

    testWidgets('Ca làm: đủ 3 trạng thái chia mục, lọc quá hạn; bấm 2 lần Tháng / Tuần',
        (tester) async {
      await sized(tester, const Size(412, 900));
      await pumpApp(tester);
      final c = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      final now = Day.of(DateTime.now());
      final repo = c.read(shiftRepositoryProvider);
      for (final (i, st) in const [
        (-40, ShiftStatus.planned),
        (0, ShiftStatus.planned),
        (0, ShiftStatus.done),
      ]) {
        await drive(
            tester,
            repo.create(ShiftInput(
                workTypes: const [WorkType.tiaCanh],
                date: Day.add(now, i),
                status: st)));
      }
      goToSubTab(c.read, AppTab.diary, 2);
      await settle(tester);
      expect(c.read(shiftStatusFilterProvider).length, 3);
      await tester.tap(find.text('Quá hạn 1'));
      await settle(tester);
      expect(find.text('1 ca quá hạn · mọi ngày'), findsOneWidget);

      Future<void> twice(String label) async {
        final f = find
            .descendant(of: find.byType(DiaryPage), matching: find.text(label))
            .first;
        await tester.tap(f);
        await tester.pump(const Duration(milliseconds: 90));
        await tester.tap(f);
        await settle(tester);
      }

      goToSubTab(c.read, AppTab.diary, 1);
      c.read(diaryMonthProvider.notifier).move(-1);
      await settle(tester);
      expect(find.text('Về tháng này'), findsNothing);
      await twice('Tháng');
      expect(c.read(diaryMonthProvider), DateTime(now.year, now.month));

      goToSubTab(c.read, AppTab.diary, 0);
      await settle(tester);
      final week = c.read(diaryWeekProvider).start;
      c.read(diaryWeekProvider.notifier).move(-1);
      await settle(tester);
      expect(c.read(diaryWeekProvider).start, isNot(week));
      await twice('Tuần');
      expect(c.read(diaryWeekProvider).start, week);
      await teardown(tester);
    });

    testWidgets('Tổng quan: dừng lướt 1 giây thì ẩn chấm, lướt tiếp ở trang cuối sang Nhật ký',
        (tester) async {
      await sized(tester, const Size(412, 900));
      await pumpApp(tester);
      await seed(tester);
      final c = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      final pages = find
          .descendant(
              of: find.byType(OverviewPage), matching: find.byType(PageView))
          .first;
      double dots() => tester
          .widget<AnimatedOpacity>(find
              .descendant(
                  of: find.byType(OverviewPage),
                  matching: find.byType(AnimatedOpacity))
              .last)
          .opacity;
      await tester.fling(pages, const Offset(-250, 0), 1200);
      await tester.pump(const Duration(milliseconds: 50));
      expect(dots(), 1);
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(dots(), 0);
      final pc = tester.widget<PageView>(pages).controller!;
      expect(pc.position.extentAfter, 0);
      expect(c.read(navControllerProvider).currentTab, AppTab.today);
      await tester.drag(pages, const Offset(-300, 0));
      await settle(tester);
      await settle(tester);
      expect(c.read(navControllerProvider).currentTab, AppTab.diary);
      await teardown(tester);
    });

    testWidgets('Lịch sử: Việc gần nhất, kiểu xem Kỷ niệm, bước ngày', (tester) async {
      await sized(tester, const Size(412, 900));
      await pumpApp(tester);
      await seed(tester);
      final ctx = tester.element(find.byType(Scaffold).first);
      Navigator.of(ctx).push(
          MaterialPageRoute<void>(builder: (_) => const HistoryPage()));
      await settle(tester);
      expect(find.text('Lịch sử'), findsWidgets);
      expect(find.text('Việc gần nhất'), findsOneWidget);
      await tester.tap(find.text('Theo mốc'));
      await settle(tester);
      expect(find.text('Tuần trước'), findsWidgets);
      await tester.tap(find.byTooltip('Ngày sau'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await teardown(tester);
    });

    testWidgets('Tab S9 dọc 800×1280: bấm ca → bảng trượt lên', (tester) async {
      await sized(tester, const Size(800, 1280));
      await pumpApp(tester);
      await seed(tester);
      await goTab(tester, 'Nhật ký');
      await tester.tap(find
          .descendant(
              of: find.byType(DiaryPage), matching: find.byType(ShiftTile))
          .first);
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byTooltip('Menu'), findsOneWidget);
      await teardown(tester);
    });

    testWidgets('Chi tiết mặt hàng 1280: Nhập kho, Sửa gợi ý tên trùng → Mở',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      await seed(tester);
      await goTab(tester, 'Kho');
      await tester.tap(find.descendant(
          of: find.byType(InventoryPage), matching: find.text('Abamectin')));
      await settle(tester);
      // Tồn và "Sau dự kiến" (không có ca dự kiến dùng).
      expect(find.text('22,5 chai'), findsNWidgets(2));

      // Nhập 5 chai → Tồn 27,5.
      await tester.tap(find.text('Nhập'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Số lượng'), '5');
      await tester.tap(find.widgetWithText(FilledButton, 'Nhập kho'));
      await settle(tester);
      expect(find.text('27,5 chai'), findsNWidgets(2));
      expect(find.text('Đã nhập 5 chai'), findsOneWidget);

      // Sửa → gõ tên gần giống "Aliette" → gợi ý trùng → Mở.
      await tester.tap(find.byTooltip('Thao tác khác'));
      await settle(tester);
      await tester.tap(find.text('Sửa'));
      await settle(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Tên *'), 'Aliete');
      await settle(tester);
      expect(find.text('Có thể trùng với mặt hàng đã có'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Gộp'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Mở'));
      await settle(tester);
      // Khung phải giờ là Aliette (tên trong khung chi tiết).
      expect(find.text('32 gói'), findsWidgets);
      expect(find.text('27,5 chai'), findsNothing);
      await teardown(tester);
    });

    testWidgets('Công thức 1280: chi tiết, Sửa → kéo thả đổi thứ tự pha',
        (tester) async {
      await sized(tester, const Size(1920, 1400));
      await pumpApp(tester, initialPrefs: const {'ui.tools.shown': 'guide,recipes'});
      await seed(tester);
      final c = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      final items = c
          .read(stockItemsProvider)
          .where((i) => i.kind.name == 'pesticide')
          .take(2)
          .toList();
      final id = await drive(
        tester,
        c.read(recipeRepositoryProvider).create(RecipeFields(
              name: 'Phun thử nghiệm',
              kind: RecipeKind.phun,
              lines: [
                RecipeLine(itemId: items[0].id, qty: 2),
                RecipeLine(itemId: items[1].id, qty: 1),
              ],
            )),
      );
      await settle(tester);

      await tester.tap(inRail(find.byIcon(Icons.science_outlined)));
      await settle(tester);
      expect(find.text('Chọn một công thức để xem chi tiết.'), findsOneWidget);
      await tester.tap(find.text('Phun thử nghiệm'));
      await settle(tester);
      expect(find.text('Thứ tự pha'), findsOneWidget);
      expect(find.text('1. ${items[0].name}'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Sửa'));
      await settle(tester);
      expect(find.byIcon(Icons.drag_indicator_rounded), findsNWidgets(2));
      final g = await tester.startGesture(
          tester.getCenter(find.byIcon(Icons.drag_indicator_rounded).at(1)));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(0, -15));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await g.up();
      await settle(tester);
      await tester.tap(find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(FilledButton, 'Lưu')));
      await settle(tester);

      final row = await drive(
          tester, c.read(recipeRepositoryProvider).recipe(id));
      expect(RecipeLine.listFrom(row.lines).map((l) => l.itemId),
          [items[1].id, items[0].id]);
      expect(find.text('1. ${items[1].name}'), findsOneWidget);
      await teardown(tester);
    });

    testWidgets('nhắc tưới: hiện ở trang Ca làm, bấm ra form điền sẵn, lưu xong thì ẩn',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      final c = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      final garden = c.read(gardenRepositoryProvider);
      await drive(tester, garden.setWaterStage('nuoi_trai'));
      await drive(tester, garden.setWaterMinutes('nuoi_trai', 40));
      await drive(
          tester,
          c.read(shiftRepositoryProvider).create(ShiftInput(
              workTypes: const [WorkType.tuoi],
              date: Day.add(Day.of(DateTime.now()), -4),
              waterMin: 25,
              status: ShiftStatus.done)));
      await settle(tester);
      // Widget Ca dự kiến ở Tổng quan.
      expect(find.byType(WaterReminderTile, skipOffstage: false), findsWidgets);
      await goTab(tester, 'Nhật ký');
      await tester.tap(find.text('Ca làm').first);
      await settle(tester);
      final tile = find.byType(WaterReminderTile);
      expect(tile, findsOneWidget);
      expect(find.descendant(of: tile, matching: find.text('Tưới 40p')),
          findsOneWidget);
      expect(find.descendant(of: tile, matching: find.text('Quá hạn 2 ngày')),
          findsOneWidget);

      await drive(tester, garden.setWaterRemind(false));
      await settle(tester);
      expect(tile, findsNothing);
      await drive(tester, garden.setWaterRemind(true));
      await settle(tester);

      await tester.tap(tile);
      await settle(tester);
      expect(find.text('Thêm ca làm'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Thêm ca');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);
      final s = c.read(shiftsProvider).firstWhere((s) => s.name == 'Tưới 40p');
      expect(Day.same(s.date, DateTime.now()), isTrue);
      expect(find.byType(WaterReminderTile, skipOffstage: false), findsNothing);
      await teardown(tester);
    });

    testWidgets('Ca làm 1280: thêm ca (tưới 20p + công), lưu mẫu, sửa ghi chú',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      await seed(tester);
      final c = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      await goTab(tester, 'Nhật ký');

      Future<void> see(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pump();
      }

      Finder inForm(Finder f) =>
          find.descendant(of: find.byType(Dialog), matching: f);

      await tester.tap(find.byType(QuickAddButton));
      await settle(tester);
      expect(find.text('Thêm ca làm'), findsOneWidget);

      await see(inForm(find.widgetWithText(FilterChip, 'Tưới')));
      await tester.tap(inForm(find.widgetWithText(FilterChip, 'Tưới')));
      await settle(tester);
      await tester.enterText(
          find.widgetWithText(TextField, 'Thời gian tưới'), '20');
      await settle(tester);
      // Tên ca tự đặt hiện làm gợi ý.
      expect(find.textContaining('Tưới 20p'), findsWidgets);

      await see(inForm(find.text('Thêm công')));
      await tester.tap(inForm(find.text('Thêm công')));
      await settle(tester);
      await tester.enterText(
          find.widgetWithText(TextField, 'Người làm'), 'Anh Tư');
      await tester.enterText(
          find.widgetWithText(TextField, 'Đơn giá / công'), '300000');
      await settle(tester);

      await see(inForm(find.widgetWithText(FilledButton, 'Thêm ca')));
      await tester.tap(inForm(find.widgetWithText(FilledButton, 'Thêm ca')));
      await settle(tester);

      final shift = c.read(shiftsProvider).firstWhere((s) => s.name == 'Tưới 20p');
      expect(shift.laborCost, 300000);
      expect(shift.waterMin, 20);
      // Thêm xong → mở chi tiết ca ở khung phải.
      expect(find.byTooltip('Menu'), findsOneWidget);

      // Lưu mẫu (trong menu tròn).
      await tester.tap(find.byTooltip('Menu'));
      await settle(tester);
      await tester.tap(find.text('Lưu mẫu'));
      await settle(tester);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Lưu')));
      await settle(tester);
      final tpl = await drive(
          tester,
          (db.select(db.shifts)..where((s) => s.tplName.isNotNull())).get());
      expect(tpl.single.tplName, 'Tưới 20p');

      // Sửa: thêm ghi chú → dải vàng ở chi tiết.
      await tester.tap(find.byTooltip('Menu'));
      await settle(tester);
      await tester.tap(find.text('Sửa'));
      await settle(tester);
      expect(find.text('Sửa ca làm'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'Ghi chú'), 'Nhớ kiểm tra béc');
      await settle(tester);
      await see(inForm(find.widgetWithText(FilledButton, 'Lưu')));
      await tester.tap(inForm(find.widgetWithText(FilledButton, 'Lưu')));
      await settle(tester);
      expect(find.text('Nhớ kiểm tra béc'), findsOneWidget);
      await teardown(tester);
    });

    testWidgets('Cài đặt màn rộng: danh mục trái, nội dung phải',
        (tester) async {
      await sized(tester, const Size(1280, 800));
      await pumpApp(tester);
      await tester.tap(inRail(find.byIcon(Icons.settings_outlined)));
      await settle(tester);
      expect(find.byType(ChoiceBar<NavSide>), findsNothing);
      await tester.tap(find.widgetWithText(ListTile, 'Cử chỉ'));
      await settle(tester);
      expect(find.byType(ChoiceBar<NavSide>), findsOneWidget);
      await teardown(tester);
    });

    group('Tổng quan (widget, kéo thả)', () {
      Future<void> enterEdit(WidgetTester tester) async {
        await tester.longPress(find.byIcon(Icons.payments_outlined).first);
        await settle(tester);
        expect(find.text('Xong'), findsOneWidget);
      }

      testWidgets('khung hình đầu bề rộng 0 rồi mới có cỡ thật: không lỗi',
          (tester) async {
        await sized(tester, Size.zero);
        await pumpApp(tester);
        while (tester.takeException() != null) {}
        tester.view.physicalSize =
            const Size(412, 915) * tester.view.devicePixelRatio;
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('cost')), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('giữ widget vào chế độ chỉnh; đổi cỡ; ẩn; Xong lưu, thoát khác thì trả lại',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        final c = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        OvItem cost() => c
            .read(ovLayoutProvider)
            .pages
            .expand((p) => p)
            .firstWhere((e) => e.id == 'cost');
        expect(cost().size, OvSize.m);

        await enterEdit(tester);
        // Đổi cỡ bằng nút Lớn ở đáy widget.
        await tester.tap(find.descendant(
            of: find.byKey(const ValueKey('cost')), matching: find.byTooltip('Lớn')));
        await settle(tester);
        expect(cost().size, OvSize.l);
        // Xong → lưu.
        await tester.tap(find.text('Xong'));
        await settle(tester);
        expect(find.text('Xong'), findsNothing);
        expect(cost().size, OvSize.l);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('ui.overview.layout'), isNotNull);

        // Vào lại, ẩn widget rồi thoát bằng cách khác → trả về bố cục cũ.
        await enterEdit(tester);
        await tester.tap(find.byIcon(Icons.remove).first);
        await settle(tester);
        expect(c.read(ovLayoutProvider).hidden, isNotEmpty);
        c.read(layoutEditingProvider.notifier).stop();
        await settle(tester);
        expect(c.read(ovLayoutProvider).hidden, isEmpty);
        await teardown(tester);
      });

      testWidgets('kéo widget sang chỗ widget khác để đổi thứ tự', (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        final c = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        List<String> ids() =>
            c.read(ovLayoutProvider).pages.first.map((e) => e.id).toList();
        expect(ids().first, 'today');
        final from = tester.getCenter(find.byIcon(Icons.today_outlined).first);
        final to = tester.getCenter(find.byIcon(Icons.payments_outlined).first);
        final g = await tester.startGesture(from);
        await tester.pump(const Duration(milliseconds: 500));
        await g.moveTo(to, timeStamp: const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 400));
        await g.up();
        await settle(tester);
        expect(ids().first, isNot('today'));
        expect(ids().indexOf('today'), greaterThan(1));
        await tester.tap(find.text('Xong'));
        await settle(tester);
        await teardown(tester);
      });

      testWidgets('1280: 3 cột trên một trang; kéo sang widget của màn khác',
          (tester) async {
        await sized(tester, const Size(1280, 900));
        await pumpApp(tester);
        final c = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        List<String> ids() => c
            .read(ovLayoutProvider)
            .pages
            .expand((p) => p)
            .map((e) => e.id)
            .toList();
        final xs = {
          for (final i in [
            Icons.today_outlined,
            Icons.payments_outlined,
            Icons.groups_outlined,
          ])
            tester.getCenter(find.byIcon(i).first).dx.round(),
        };
        expect(xs.length, 3); // mỗi widget một cột
        // Widget của màn hình thứ hai cũng hiện ngay trên trang.
        final labor = find.byIcon(Icons.groups_outlined).first;
        expect(labor, findsOneWidget);
        final g = await tester.startGesture(
            tester.getCenter(find.byIcon(Icons.payments_outlined).first));
        await tester.pump(const Duration(milliseconds: 500));
        await g.moveTo(tester.getCenter(labor));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        await g.up();
        await settle(tester);
        expect(ids().indexOf('cost'), greaterThan(ids().indexOf('stock')));
        expect(ids().length, 9);
        expect(find.text('Thêm màn hình'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Xong'));
        await settle(tester);
        await teardown(tester);
      });

      testWidgets('360: không còn thanh Kỳ; mỗi widget chọn Tuần, Tháng, Năm, Vụ, Tất cả và nhớ lại',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester);
        final c = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        expect(find.byTooltip('Chọn loại kỳ'), findsNothing);
        expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
        final pills = find.byWidgetPredicate((w) => w is OvPills && w.id == 'cost');
        expect(c.read(ovWidgetPeriodProvider('cost')), OvPeriod.month);
        for (final p in [OvPeriod.season, OvPeriod.week, OvPeriod.year]) {
          await tester.tap(
              find.descendant(of: pills, matching: find.text(p.label)));
          await settle(tester);
          expect(c.read(ovWidgetPeriodProvider('cost')), p);
          expect(c.read(ovWidgetPeriodProvider('shifts')), OvPeriod.month);
          expect(tester.takeException(), isNull);
        }
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('ui.overview.periods'), contains('year'));
        await tester.tap(
            find.descendant(of: pills, matching: find.text('Tất cả')));
        await settle(tester);
        expect(c.read(ovWidgetPeriodProvider('cost')), OvPeriod.all);
        await teardown(tester);
      });
    });

    testWidgets('nạp mẫu → Ghi nhanh → Hoàn tác → mở bảng thao tác ca',
        (tester) async {
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
          tester.element(find.byType(FarmDiaryApp)));
      await drive(tester, container.read(demoSeederProvider).run());
      await settle(tester);
      expect(find.text('Chưa có dữ liệu'), findsNothing);

      // Kho có mặt hàng thật (xếp theo tên; danh sách dựng lười nên kiểm
      // tra mặt hàng đầu tiên).
      await tester.tap(find.text('Kho').first);
      await settle(tester);
      expect(find.text('Abamectin'), findsOneWidget);
      expect(find.textContaining('mặt hàng'), findsWidgets);

      Future<int> countShifts() async => (await drive(
              tester,
              (db.select(db.shifts)..where((s) => s.deleted.equals(false)))
                  .get()))
          .length;

      // Thêm 1 ca dự kiến (như bấm Ghi nhanh trước đây).
      await tester.tap(find.text('Tổng quan').first);
      await settle(tester);
      final before = await countShifts();
      await drive(
          tester,
          container.read(shiftRepositoryProvider).create(ShiftInput(
              workTypes: const [WorkType.phunLa],
              date: DateTime.now().add(const Duration(days: 1)))));
      await settle(tester);
      expect(await countShifts(), before + 1);

      // Bấm một ca ở "Ca làm dự kiến" → mở bảng thao tác.
      // Chỉ tìm trong trang Hôm nay (các trang khác được giữ sống ngoài màn hình).
      final tile = find
          .descendant(
              of: find.byType(OverviewPage), matching: find.byType(ShiftTile))
          .first;
      // Ca đã hiện sẵn nên không cuộn: cuộn cho ca nằm đúng mép trên rồi mở bảng
      // gây lỗi cây semantics của Flutter (object.dart, geometry null) ở 800×600.
      await tester.tap(tile);
      await settle(tester);
      expect(find.byTooltip('Menu'), findsOneWidget);

      await teardown(tester);
    });

    group('Điều hướng & cử chỉ (điện thoại 412×915)', () {
      const phone = Size(412, 915);
      ProviderContainer container(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
      int tabIndex(WidgetTester tester) =>
          container(tester).read(navControllerProvider).currentIndex.value;
      Future<void> back(WidgetTester tester) async {
        await tester.binding.handlePopRoute();
        await settle(tester);
      }

      testWidgets('thanh chức năng Dưới ↔ Trên, lưu ui.tabBarPos; điều hướng luôn dưới',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        Finder fn() => find.descendant(
            of: find.byType(DiaryPage), matching: find.byType(PillSegmented));
        // Mặc định Dưới: thanh chức năng nằm dưới nội dung, trên thanh điều hướng.
        final navY = tester.getCenter(find.byType(PillNavBar)).dy;
        expect(navY, greaterThan(800));
        expect(tester.getCenter(fn()).dy, greaterThan(650));
        expect(tester.getCenter(fn()).dy, lessThan(navY));

        container(tester)
            .read(appSettingsProvider.notifier)
            .setTabBarPos(TabBarPos.top);
        await settle(tester);
        expect(tester.getCenter(fn()).dy, lessThan(200));
        // Thanh điều hướng 4 tab vẫn ở dưới.
        expect(tester.getCenter(find.byType(PillNavBar)).dy, greaterThan(800));
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('ui.tabBarPos'), 'top');
        expect(await drive(tester, db.select(db.outbox).get()), isEmpty);
        await teardown(tester);
      });
      testWidgets('mở app luôn vào Hôm nay, không nhớ tab cũ', (tester) async {
        await sized(tester, phone);
        final prefsOnly = {'ui.view.tab': 3};
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
        SharedPreferences.setMockInitialValues(prefsOnly);
        final prefs = await SharedPreferences.getInstance();
        await tester.pumpWidget(ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
            dayReminderEnabledProvider.overrideWithValue(false),
          homeWidgetEnabledProvider.overrideWithValue(false),
          donatePromptEnabledProvider.overrideWithValue(false),
            systemNotificationsEnabledProvider.overrideWithValue(false),
            otaAutoCheckProvider.overrideWithValue(false),
            onboardingAutoProvider.overrideWithValue(false),
            systemLanguageProvider.overrideWithValue('vi'),
          ],
          child: const FarmDiaryApp(),
        ));
        await settle(tester);
        expect(tabIndex(tester), 0);
        await teardown(tester);
      });
      testWidgets('mở lại đúng tab con, Back theo thứ tự', (tester) async {
        await sized(tester, phone);
        await pumpApp(tester,
            initialPrefs: {'ui.view.tab': 3, 'ui.view.stats': 3});
        expect(tabIndex(tester), 3);
        // Thống kê mở ở tab con "Tổng kết".
        expect(find.text('Việc đã làm'), findsOneWidget);

        // Back 1: về tab con đầu (Tiền), ghi nhớ lại.
        await back(tester);
        expect(tabIndex(tester), 3);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt('ui.view.stats'), 0);

        // Back 2: về Hôm nay. Back 3: nhắc bấm lần nữa để thoát.
        await back(tester);
        expect(tabIndex(tester), 0);
        await back(tester);
        expect(find.text('Bấm Back lần nữa để thoát'), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('cuộn xuống thu thanh lọc, cuộn lên hiện lại; điều hướng luôn hiện',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        await seed(tester);
        final visible = container(tester).read(barsVisibleProvider);
        final list = find
            .descendant(
                of: find.byType(DiaryPage), matching: find.byType(Scrollable))
            .first;
        await tester.drag(list, const Offset(0, -400));
        await settle(tester);
        expect(visible.value, isFalse);
        expect(find.byType(PillNavBar), findsOneWidget);
        // Mặc định cuộn xuống ẩn luôn tên trang + thanh công cụ.
        expect(find.byIcon(Icons.settings_outlined), findsNothing);

        await tester.drag(list, const Offset(0, 120));
        await settle(tester);
        expect(visible.value, isTrue);
        expect(find.byType(PillNavBar), findsOneWidget);
        expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('Nhật ký › Tháng: vuốt lên ẩn thanh, vuốt xuống hiện lại (không bị khóa cuộn)',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        await seed(tester);
        await tester.tap(find.text('Tháng'));
        await settle(tester);
        final visible = container(tester).read(barsVisibleProvider);
        final list = find
            .descendant(
                of: find.byType(DiaryPage), matching: find.byType(Scrollable))
            .first;
        await tester.drag(list, const Offset(0, -300));
        await settle(tester);
        expect(visible.value, isFalse);
        // Thanh đã ẩn, trang dài thêm (có thể vừa khít) — vẫn phải kéo được.
        await tester.drag(list, const Offset(0, 300));
        await settle(tester);
        expect(visible.value, isTrue);
        await teardown(tester);
      });

      testWidgets('Bấm lại nút điều hướng: ẩn thanh công cụ + thanh chức năng, bấm nữa thì hiện',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        await seed(tester);
        Finder nav(String t) => find.descendant(
            of: find.byType(PillNavBar), matching: find.bySemanticsLabel(t));
        final week = find.text('Tuần').hitTestable();
        final gear = find.byIcon(Icons.settings_outlined).hitTestable();
        expect(week, findsWidgets);
        expect(gear, findsOneWidget);

        await tester.tap(nav('Nhật ký'));
        await settle(tester);
        expect(week, findsNothing);
        expect(gear, findsNothing);
        expect(find.byType(PillNavBar).hitTestable(), findsOneWidget);
        expect(tabIndex(tester), 1);

        // Cuộn lên / xuống không làm hiện lại, bấm nút mới hiện.
        final list = find
            .descendant(
                of: find.byType(DiaryPage), matching: find.byType(Scrollable))
            .first;
        await tester.drag(list, const Offset(0, -200));
        await settle(tester);
        await tester.drag(list, const Offset(0, 300));
        await settle(tester);
        expect(week, findsNothing);
        await tester.tap(nav('Nhật ký'));
        await settle(tester);
        expect(week, findsWidgets);
        expect(gear, findsOneWidget);

        // Ẩn ở một trang thì mọi trang cùng ẩn, hiện thì cùng hiện.
        await tester.tap(nav('Nhật ký'));
        await settle(tester);
        for (final (label, i) in [('Kho', 2), ('Thống kê', 3), ('Tổng quan', 0)]) {
          await tester.tap(nav(label));
          await settle(tester);
          expect(tabIndex(tester), i);
          expect(gear, findsNothing);
        }
        await tester.tap(nav('Tổng quan'));
        await settle(tester);
        expect(gear, findsOneWidget);
        await tester.tap(nav('Nhật ký'));
        await settle(tester);
        expect(gear, findsOneWidget);
        expect(week, findsWidgets);
        await teardown(tester);
      });

      testWidgets('Bấm lại nút điều hướng ở màn lớn và điện thoại xoay ngang',
          (tester) async {
        for (final size in const [
          Size(1280, 800),
          Size(1920, 1080),
          Size(800, 1280),
          Size(915, 412),
        ]) {
          await sized(tester, size);
          await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
          await seed(tester);
          final c = container(tester);
          final nav = c.read(navControllerProvider);
          final width = tester.getSize(find.byType(DiaryPage)).width;
          nav.tapIndex(1);
          await settle(tester);
          expect(c.read(barsTapHiddenProvider).value, isTrue);
          expect(tester.getSize(find.byType(DiaryPage)).width,
              greaterThanOrEqualTo(width));
          expect(tester.takeException(), isNull);
          nav.tapIndex(1);
          await settle(tester);
          expect(c.read(barsTapHiddenProvider).value, isFalse);
          expect(tester.getSize(find.byType(DiaryPage)).width, width);
          await teardown(tester);
        }
      });

      testWidgets('Kho: cuộn tới cuối, thanh ẩn thì đáy trang sát màn hình, nút tìm kiếm nằm dưới cùng',
          (tester) async {
        for (final hideNav in [true, false]) {
          await sized(tester, phone);
          await pumpApp(tester,
              initialPrefs: {'ui.view.tab': 2, 'ui.hideNav': hideNav});
          await seed(tester);
          final c = container(tester);
          // Đủ mặt hàng để trang dài hơn màn hình.
          for (var i = 0; i < 24; i++) {
            await drive(
                tester,
                c.read(stockRepositoryProvider).createItem(
                    kind: StockKind.pesticide,
                    name: 'Thuốc $i',
                    groupName: i.isEven ? 'Nhóm A' : 'Nhóm B',
                    unit: 'chai'));
          }
          await settle(tester);
          final list = find
              .descendant(
                  of: find.byType(InventoryPage),
                  matching: find.byWidgetPredicate((w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down))
              .first;
          final pos = tester.state<ScrollableState>(list).position;
          // Đỉnh nội dung trên màn hình (tính cả khi tên trang thu lại).
          double y() => tester.getTopLeft(list).dy - pos.pixels;
          await tester.fling(list, const Offset(0, -500), 4000);
          var last = y();
          for (var i = 0; i < 200; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            // Quán tính tới cuối trang: nội dung không tụt ngược lần nào.
            expect(y(), lessThanOrEqualTo(last + 0.2));
            last = y();
          }
          expect(c.read(barsVisibleProvider).value, isFalse);
          expect(pos.extentAfter, lessThan(1));
          final low = hideNav ? 12.0 : 78.0;
          final search = tester.getRect(find.byType(FloatButton));
          final top = tester.getRect(find.byKey(const ValueKey('scroll-top')));
          expect(phone.height - search.bottom, lessThan(low + 20));
          expect((search.center.dy - top.center.dy).abs(), lessThan(3));
          expect(search.right, lessThanOrEqualTo(top.left + 4));
          await teardown(tester);
        }
      });

      testWidgets('Bấm widget Tổng quan: trang mở ra ở đúng kỳ của widget',
          (tester) async {
        for (final (id, icon, shifts) in [
          ('cost', Icons.payments_outlined, false),
          ('shifts', Icons.agriculture_outlined, true),
          ('labor', Icons.groups_outlined, false),
          ('harvest', Icons.shopping_basket_outlined, false),
        ]) {
          for (final p in OvPeriod.values) {
            await sized(tester, const Size(412, 2400));
            await pumpApp(tester, initialPrefs: {
              'ui.overview.periods': '{"$id":"${p.name}"}',
              'ui.overview.layout': '{"pages":[[{"id":"$id","s":0}]],"hidden":[]}',
            });
            final c = container(tester);
            await tester.tap(find
                .descendant(
                    of: find.byType(OverviewPage), matching: find.byIcon(icon))
                .first);
            await settle(tester);
            expect(tabIndex(tester), shifts ? 1 : 3);
            final got =
                c.read(shifts ? shiftPeriodProvider : moneyPeriodProvider).kind;
            expect(got, p.kind);
            expect(c.read(shifts ? shiftSpanProvider : moneySpanProvider).label,
                c.read(ovWidgetSpanProvider(id)).span.label);
            expect(tester.takeException(), isNull);
            await teardown(tester);
          }
        }
      });

      testWidgets('Trang ngắn: ẩn thanh khi đang kéo thì trang không nhảy ngược',
          (tester) async {
        for (final (tab, h, hideNav) in [
          (0, 1100.0, false),
          (0, 1100.0, true),
          (1, 1400.0, false),
          (1, 1400.0, true),
        ]) {
          await sized(tester, Size(412, h));
          await pumpApp(tester, initialPrefs: {
            'ui.view.tab': tab,
            'ui.hideNav': hideNav,
          });
          if (tab == 1) await seed(tester);
          final visible = container(tester).read(barsVisibleProvider);
          final list = find
              .descendant(
                  of: find.byType(tab == 0 ? OverviewPage : DiaryPage),
                  matching: find.byWidgetPredicate((w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down))
              .first;
          final pos = tester.state<ScrollableState>(list).position;
          double y() => tester.getTopLeft(list).dy - pos.pixels;
          final g = await tester.startGesture(tester.getCenter(list));
          var last = y();
          for (var i = 0; i < 40; i++) {
            await g.moveBy(const Offset(0, -4));
            await tester.pump(const Duration(milliseconds: 16));
            // Ngón tay đang đẩy lên: nội dung chỉ đi lên hoặc đứng yên.
            expect(y(), lessThanOrEqualTo(last + 0.2));
            last = y();
          }
          // Trang không đủ dài để ẩn thanh thì thanh đứng yên.
          final shown = visible.value;
          await g.up();
          // Nhấc tay: trang đứng yên, thanh không bật / tắt.
          for (var i = 0; i < 90; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(y(), lessThanOrEqualTo(last + 0.2));
            last = y();
            expect(visible.value, shown);
          }
          expect(pos.pixels, lessThanOrEqualTo(pos.maxScrollExtent + 56));
          await tester.drag(list, const Offset(0, 200));
          await settle(tester);
          expect(visible.value, isTrue);
          await teardown(tester);
        }
      });

      testWidgets('trượt ngón tay trên thanh điều hướng: trang chuyển theo cùng lúc',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester);
        final bar = find.byType(PillNavBar);
        final r = tester.getRect(bar);
        final g = await tester.startGesture(Offset(r.left + 30, r.center.dy));
        await tester.pump(const Duration(milliseconds: 50));
        await g.moveTo(Offset(r.left + r.width * 0.5, r.center.dy));
        await settle(tester);
        // Chưa nhấc tay mà trang đã chuyển.
        expect(tabIndex(tester), greaterThan(0));
        await g.up();
        await settle(tester);
        await teardown(tester);
      });
      testWidgets('vuốt ngang lịch Tháng: chỉ lịch sang tháng kế, không đổi tab',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        await seed(tester);
        await tester.tap(find.text('Tháng'));
        await settle(tester);
        final now = DateTime.now();
        final next = DateTime(now.year, now.month + 1);
        expect(find.text(VnFormat.monthYear(now)), findsOneWidget);
        await tester.fling(find.text('CN').first, const Offset(-300, 0), 1200);
        await settle(tester);
        expect(find.text(VnFormat.monthYear(next)), findsOneWidget);
        expect(find.text(VnFormat.monthYear(now)), findsNothing);
        expect(find.byType(DiaryPage), findsOneWidget);
        expect(
            ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)))
                .read(navControllerProvider)
                .currentIndex
                .value,
            1);
        await teardown(tester);
      });

      testWidgets('Kho: thẻ nhóm, tìm không dấu, Back đóng tìm, lọc, bảng',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 2});
        await seed(tester);
        Finder inKho(Finder f) =>
            find.descendant(of: find.byType(InventoryPage), matching: f);

        expect(inKho(find.textContaining('Kho phân thuốc')), findsOneWidget);
        // Ô tổng hợp mặc định ẩn (bật lại trong menu Xem).
        expect(inKho(find.text('Giá trị tồn')), findsNothing);
        expect(inKho(find.text('Abamectin')), findsOneWidget);

        // Tìm "kali trang" (không dấu) → chỉ còn Kali trắng.
        await tester.tap(find.byTooltip('Tìm mặt hàng'));
        await settle(tester);
        await tester.enterText(inKho(find.byType(TextField)), 'kali trang');
        await settle(tester);
        expect(inKho(find.text('Kali trắng')), findsOneWidget);
        expect(inKho(find.text('Abamectin')), findsNothing);

        // Back: đóng ô tìm kiếm trước, vẫn ở Kho.
        await back(tester);
        expect(tabIndex(tester), 2);
        expect(inKho(find.byType(TextField)), findsNothing);
        expect(inKho(find.text('Abamectin')), findsOneWidget);

        // Lọc "Đã hết" (dữ liệu mẫu không có) → báo trống; lưu bộ lọc.
        await tester.tap(find.byTooltip('Lọc theo mức tồn'));
        await settle(tester);
        await tester.tap(find.textContaining('Đã hết').last);
        await settle(tester);
        expect(inKho(find.text('Không có mặt hàng phù hợp.')), findsOneWidget);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('ui.view.stock.filter'), 'out');
        await tester.tap(find.byTooltip('Lọc theo mức tồn'));
        await settle(tester);
        await tester.tap(find.textContaining('Tất cả').last);
        await settle(tester);

        // Dạng bảng: có tiêu đề cột, lưu kiểu xem.
        await tester.tap(find.byTooltip('Xem dạng bảng'));
        await settle(tester);
        expect(inKho(find.text('Giá trị')), findsOneWidget);
        expect(prefs.getString('ui.view.stock.mode'), 'table');
        await teardown(tester);
      });

      testWidgets('vuốt ô ca: trái Nhân bản, phải Xong/Chưa làm',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        await seed(tester);
        Future<int> countShifts() async => (await drive(
                tester,
                (db.select(db.shifts)..where((s) => s.deleted.equals(false)))
                    .get()))
            .length;
        final today = DateTime.now();
        final tiles = tester
            .widgetList<ShiftTile>(find.descendant(
                of: find.byType(DiaryPage), matching: find.byType(ShiftTile)))
            .where((t) => !DateTime(t.shift.date.year, t.shift.date.month,
                    t.shift.date.day)
                .isAfter(DateTime(today.year, today.month, today.day)))
            .toList();
        expect(tiles, isNotEmpty);
        final shift = tiles.first.shift;
        final tile = find.byKey(ValueKey('swipe-${shift.id}'));

        // Vuốt trái → Nhân bản (+1 ca).
        final before = await countShifts();
        await drive(tester,
            Scrollable.ensureVisible(tester.element(tile), alignment: 0.3));
        await settle(tester);
        await tester.drag(tile, const Offset(-300, 0));
        await settle(tester);
        // Hỏi lại trước khi nhân bản: Hủy → không tạo ca.
        expect(find.text('Nhân bản ca sang hôm nay?'), findsOneWidget);
        await tester.tap(find.text('Hủy'));
        await settle(tester);
        expect(await countShifts(), before);
        await tester.drag(tile, const Offset(-300, 0));
        await settle(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Nhân bản'));
        await settle(tester);
        expect(await countShifts(), before + 1);
        expect(find.text('Đã nhân bản sang hôm nay'), findsOneWidget);
        expect(find.text('Hoàn tác'), findsNothing);

        // Vuốt phải → Xong (ca Chưa làm/Đang làm) hoặc Chưa làm (ca đã xong).
        final pending = shift.status.isPending;
        await tester.drag(tile, const Offset(300, 0));
        await settle(tester);
        expect(
            find.text(pending ? 'Đã đánh dấu Xong' : 'Đã chuyển về Chưa làm'),
            findsOneWidget);
        final after = container(tester)
            .read(shiftsProvider)
            .firstWhere((s) => s.id == shift.id);
        expect(after.status.isPending, !pending);
        await teardown(tester);
      });
    });

    group('Tiền (Lượt 3)', () {
      Future<void> twoWorkShifts(WidgetTester tester) async {
        final container = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        final repo = container.read(shiftRepositoryProvider);
        for (var i = 0; i < 2; i++) {
          await drive(
            tester,
            repo.create(ShiftInput(
              workTypes: const [WorkType.tiaCanh],
              date: DateTime.now(),
              status: ShiftStatus.done,
              labor: const [LaborInput(worker: 'Tư', unitPrice: 300000)],
            )),
          );
        }
        await settle(tester);
      }

      Finder inMoney(Finder f) =>
          find.descendant(of: find.byType(MoneyView), matching: f);

      Future<void> subTab(WidgetTester tester, String label) async {
        await tester.tap(find.descendant(
            of: find.byWidgetPredicate(
                (w) => w is PillSegmented || w is FloatSegments),
            matching: find.text(label)));
        await settle(tester);
      }

      testWidgets('Công: theo việc, trả công tích tất cả → Còn = 0, Hoàn tác',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester);
        await twoWorkShifts(tester);
        await goTab(tester, 'Thống kê');
        await tester.tap(find.descendant(
            of: find.byType(PillSegmented), matching: find.text('Tiền')).first);
        await settle(tester);

        expect(find.text('Tư · 2 công'), findsOneWidget);
        await tester.tap(inMoney(find.text('Theo việc')));
        await settle(tester);
        expect(find.text(WorkType.labelOf(WorkType.tiaCanh.code)), findsOneWidget);
        await tester.tap(inMoney(find.text('Theo tên')));
        await settle(tester);

        await tester.tap(find.text('Trả công').first);
        await settle(tester);
        expect(find.text('Trả tiền công'), findsOneWidget);
        final dialog = find.byType(Dialog);
        await tester.tap(
            find.descendant(of: dialog, matching: find.text('Tư')));
        await settle(tester);
        await tester.tap(
            find.descendant(of: dialog, matching: find.text('Chọn tất cả')));
        await settle(tester);
        expect(find.text('Trả 600k đ'), findsOneWidget);
        await tester.tap(find.text('Trả 600k đ'));
        await settle(tester);

        final pays = await drive(tester, db.select(db.payments).get());
        expect(pays.single.amount, 600000);
        final paid = await drive(
            tester,
            (db.select(db.labor)..where((l) => l.paidBy.isNotNull())).get());
        expect(paid, hasLength(2));

        await teardown(tester);
      });

      testWidgets('Chi phí: thêm khoản Điện, xuất hiện theo loại và theo ngày',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester);
        await goTab(tester, 'Thống kê');
        await tester.tap(find.descendant(
            of: find.byType(PillSegmented), matching: find.text('Tiền')).first);
        await settle(tester);
        await subTab(tester, 'Chi phí');
        expect(find.text('Chưa có chi phí nào trong kỳ này.'), findsOneWidget);

        await tester.tap(inMoney(find.text('Thêm')));
        await settle(tester);
        expect(find.text('Thêm chi phí'), findsOneWidget);
        await tester.enterText(
            find.widgetWithText(TextField, 'Số tiền'), '800000');
        await settle(tester);
        await tester.tap(find.descendant(
            of: find.byType(Dialog), matching: find.text('Lưu')));
        await settle(tester);

        final rows = await drive(tester, db.select(db.expenses).get());
        expect(rows.single.amount, 800000);
        expect(rows.single.category, ExpenseCategory.dien);
        expect(find.text('Điện'), findsWidgets);
        await tester.tap(inMoney(find.text('Theo ngày')));
        await settle(tester);
        expect(find.text(VnFormat.date(DateTime.now())), findsWidgets);
        await teardown(tester);
      });

      testWidgets('Thống kê › Tổng chi: biểu đồ Cột/Tròn, tổng kết mùa, ghi đợt thu hoạch, xuất dữ liệu',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        final sent = <ExportFile>[];
        var twoStep = false;
        bool Function() result = () => true;
        await pumpApp(tester, extraOverrides: [
          exportShareProvider.overrideWithValue((files) async {
            sent.addAll(files);
            return result();
          }),
          exportTwoStepProvider.overrideWith((_) => twoStep),
          exportShareOnlyProvider.overrideWithValue(true),
        ]);
        await twoWorkShifts(tester);
        await goTab(tester, 'Thống kê');
        await subTab(tester, 'Tổng chi');
        expect(find.textContaining('Chi phí gộp'), findsOneWidget);
        expect(find.byType(BarChart), findsOneWidget);
        await tester.tap(find.text('Tròn'));
        await settle(tester);
        expect(find.byType(PieChart), findsOneWidget);
        // Nút biểu đồ tròn từng ô: bật, nhớ lại, tắt.
        expect(find.byType(SharePie), findsNothing);
        await tester.tap(find.byKey(const ValueKey('pie.cost.total')));
        await settle(tester);
        expect(find.byType(SharePie), findsOneWidget);
        expect((await SharedPreferences.getInstance()).getString(PieTilesNotifier.kKey),
            'cost.total');
        await tester.tap(find.byKey(const ValueKey('pie.cost.total')));
        await settle(tester);
        expect(find.byType(SharePie), findsNothing);

        // Xuất dữ liệu nằm trong menu giữ nút + (chỉ ở Thống kê › Tổng chi).
        await tester.longPress(find.byType(QuickAddButton).first);
        await settle(tester);
        await tester.tap(find.text('Xuất dữ liệu'));
        await settle(tester);
        Finder inExport(String t) => find.descendant(
            of: find.byType(Dialog), matching: find.text(t));
        await tester.tap(inExport('Tất cả'));
        await settle(tester);
        expect(find.byTooltip('Kỳ trước'), findsNothing);
        await tester.tap(inExport('Tùy chỉnh'));
        await settle(tester);
        expect(inExport('Từ ngày'), findsOneWidget);
        await tester.tap(inExport('Năm'));
        await settle(tester);
        // Mở ra chọn sẵn hết các ca; bỏ hết thì không xuất được.
        expect(inExport('Đã chọn 2 / 2 ca'), findsOneWidget);
        await tester.tap(inExport('Bỏ chọn hết'));
        await settle(tester);
        expect(
            tester
                .widget<FilledButton>(find.ancestor(
                    of: inExport('Chia sẻ PDF'),
                    matching: find.byType(FilledButton)))
                .onPressed,
            isNull);
        await tester.tap(find
            .descendant(of: find.byType(Dialog), matching: find.byType(Checkbox))
            .first);
        await settle(tester);
        expect(inExport('Đã chọn 1 / 2 ca'), findsOneWidget);
        await tester.tap(inExport('Chia sẻ PDF'));
        for (var i = 0; i < 60 && sent.isEmpty; i++) {
          await settle(tester);
        }
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(sent.single.name, startsWith('farm-diary_ca-lam_'));
        expect(PdfText(sent.single.bytes).pages, 1);
        expect(find.byType(Dialog), findsNothing);
        expect((await SharedPreferences.getInstance()).getString('ui.export.kind'),
            'year');
        await tester.pump(const Duration(seconds: 5));
        await settle(tester);

        // Web: tạo file trước, bấm Chia sẻ sau; hủy hay lỗi thì file vẫn còn.
        twoStep = true;
        ProviderScope.containerOf(tester.element(find.byType(QuickAddButton).first))
            .invalidate(exportTwoStepProvider);
        sent.clear();
        await tester.longPress(find.byType(QuickAddButton).first);
        await settle(tester);
        await tester.tap(find.text('Xuất dữ liệu'));
        await settle(tester);
        expect(inExport('Lưu về máy'), findsNothing);
        await tester.tap(inExport('Chi phí, công'));
        await settle(tester);
        expect(inExport('Kèm ảnh'), findsNothing);
        await tester.tap(inExport('Tạo file PDF'));
        for (var i = 0; i < 60 && inExport('Đã tạo file PDF').evaluate().isEmpty; i++) {
          await settle(tester);
        }
        expect(sent, isEmpty);
        result = () => throw StateError('connection was closed!');
        await tester.tap(inExport('Chia sẻ / Lưu'));
        await settle(tester);
        expect(find.textContaining('Mất kết nối với dữ liệu'), findsOneWidget);
        result = () => false;
        await tester.tap(inExport('Chia sẻ / Lưu'));
        await settle(tester);
        expect(inExport('Đã tạo file PDF'), findsOneWidget);
        expect(inExport(sent.last.name), findsOneWidget);
        result = () => true;
        await tester.tap(inExport('Chia sẻ / Lưu'));
        await settle(tester);
        expect(sent, hasLength(3));
        expect(find.byType(Dialog), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await settle(tester);

        // Tổng kết mùa đã gộp vào Tổng kết: chọn kỳ Vụ.
        await subTab(tester, 'Tổng kết');
        await tester.tap(find.descendant(of: find.byType(PeriodBar), matching: find.text('Vụ')));
        await settle(tester);
        await tester.ensureVisible(find.text('Ghi đợt'));
        await settle(tester);
        expect(find.text('Chưa ghi đợt thu hoạch nào.'), findsOneWidget);
        await tester.tap(find.text('Ghi đợt'));
        await settle(tester);
        expect(find.text('Đợt 1'), findsOneWidget);
        await tester.enterText(
            find.widgetWithText(TextField, 'Sản lượng').first, '100');
        await tester.enterText(
            find.widgetWithText(TextField, 'Đơn giá').first, '100000');
        await settle(tester);
        await tester.tap(find.descendant(
            of: find.byType(Dialog), matching: find.text('Lưu')));
        await settle(tester);
        expect(find.textContaining('Đợt 1 ·'), findsOneWidget);
        expect(find.text('Lợi nhuận ròng'), findsOneWidget);
        final g = await drive(tester, db.select(db.harvestGrades).get());
        expect(g.single.kg, 100);
        expect(g.single.pricePerKg, 100000);
        await teardown(tester);
      });

      testWidgets('Điện thoại 360: Công / Chi phí / Thống kê (Việc, Tổng chi, Tổng kết) không tràn',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester);
        await twoWorkShifts(tester);
        final nav = ProviderScope.containerOf(
                tester.element(find.byType(FarmDiaryApp)))
            .read(navControllerProvider);
        nav.goTo(AppTab.stats);
        await settle(tester);
        await subTab(tester, 'Tiền');
        await subTab(tester, 'Chi phí');
        nav.goTo(AppTab.stats);
        await settle(tester);
        await subTab(tester, 'Tổng chi');
        await tester.tap(find.text('Tròn'));
        await settle(tester);
        await subTab(tester, 'Tổng kết');
        expect(find.text('Việc đã làm'), findsOneWidget);
        expect(find.text('Tỉa cành'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('pie.recap.work')));
        await settle(tester);
        expect(find.byType(SharePie), findsOneWidget);
        expect(tester.takeException(), isNull);
        await subTab(tester, 'Việc');
        expect(tester.takeException(), isNull);
        nav.goTo(AppTab.stats);
        await settle(tester);
        await subTab(tester, 'Tiền');
        await subTab(tester, 'Công');
        expect(tester.takeException(), isNull);
        // Để cuối: cuộn trang làm thanh tab tự ẩn.
        nav.goTo(AppTab.stats);
        await settle(tester);
        await subTab(tester, 'Việc');
        for (final id in ['work.status', 'work.byType']) {
          final b = find.byKey(ValueKey('pie.$id'));
          await tester.ensureVisible(b);
          await settle(tester);
          await tester.tap(b);
          await settle(tester);
        }
        expect(find.byType(SharePie), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
    });

    group('Hôm nay (Lượt 3)', () {
      for (final size in const [Size(360, 780), Size(412, 915), Size(1920, 955)]) {
        testWidgets('${size.width.toInt()}×${size.height.toInt()}: dữ liệu mẫu, cuộn hết trang không tràn',
            (tester) async {
          await sized(tester, size);
          await pumpApp(tester);
          await seed(tester);
          final list = find.byType(Scrollable).first;
          for (var i = 0; i < 6; i++) {
            await tester.drag(list, const Offset(0, -400));
            await settle(tester);
          }
          expect(tester.takeException(), isNull);
          await teardown(tester);
        });
      }
    });

    group('Thư viện ảnh (Lượt 3)', () {
      final jpg = Uint8List.fromList(
          img.encodeJpg(img.Image(width: 16, height: 12), quality: 60));

      /// 3 ảnh: Phân thuốc (hôm nay, Bao bì), Vật tư (hôm qua, Hóa đơn),
      /// Ca làm (hôm nay, không nhãn).
      Future<void> threePhotos(WidgetTester tester) async {
        final c = ProviderScope.containerOf(
            tester.element(find.byType(FarmDiaryApp)));
        final images = c.read(imageRepositoryProvider);
        final stock = c.read(stockRepositoryProvider);
        final now = DateTime.now();
        String ymd(DateTime d) => '${d.year}-'
            '${d.month.toString().padLeft(2, '0')}-'
            '${d.day.toString().padLeft(2, '0')}';
        Future<String> blob() => drive(
            tester,
            images.put(CompressedImage(
                full: jpg, thumb: jpg, width: 16, height: 12)));

        final p = await drive(
            tester,
            stock.createItem(
                kind: StockKind.pesticide, name: 'Aliette', unit: 'gói'));
        final v = await drive(
            tester,
            stock.createItem(
                kind: StockKind.supply, name: 'Dây buộc', unit: 'cuộn'));
        await drive(
            tester,
            stock.addImages(p, [
              ItemImage(
                  id: 'i1',
                  name: 'aliette_bao-bi_1.jpg',
                  tag: ImageTag.packaging,
                  shotDate: now,
                  local: await blob()),
            ]));
        await drive(
            tester,
            stock.addImages(v, [
              ItemImage(
                  id: 'i2',
                  name: 'day-buoc_hoa-don_1.jpg',
                  tag: ImageTag.invoice,
                  shotDate: now.subtract(const Duration(days: 1)),
                  local: await blob()),
            ]));
        await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
              workTypes: const [WorkType.tuoi],
              date: now,
              status: ShiftStatus.done,
              images: [
                {
                  'id': 'i3',
                  'name': 'tuoi_1.jpg',
                  'shotDate': ymd(now),
                  'local': await blob(),
                }
              ],
            )));
        await settle(tester);
      }

      void openLibrary(WidgetTester tester) => goToSubTab(
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)))
              .read,
          AppTab.inventory,
          InventorySub.library);

      testWidgets('412: lọc nguồn / nhãn, Ngày-Tuần-Tháng, sắp xếp, nhãn tên trên ô',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        await threePhotos(tester);
        openLibrary(tester);
        await settle(tester);

        expect(find.text('Aliette'), findsOneWidget);
        expect(find.text('Dây buộc'), findsOneWidget);
        expect(find.text('3 ảnh'), findsNothing); // theo ngày: 2 + 1
        expect(find.text('Hôm nay'), findsOneWidget);
        expect(find.text('Hôm qua'), findsOneWidget);

        // Lọc theo nguồn.
        await tester.tap(find.widgetWithText(ChoiceChip, 'Phân thuốc'));
        await settle(tester);
        expect(find.text('Aliette'), findsOneWidget);
        expect(find.text('Dây buộc'), findsNothing);
        // Lọc theo nhãn ảnh.
        await tester.tap(find.byTooltip('Lọc theo nhãn'));
        await settle(tester);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Bao bì'));
        await settle(tester);
        expect(find.text('Aliette'), findsOneWidget);
        await tester.tap(find.byTooltip('Nhãn: Bao bì'));
        await settle(tester);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Mọi nhãn'));
        await settle(tester);
        await tester.tap(find.widgetWithText(ChoiceChip, 'Tất cả'));
        await settle(tester);
        expect(find.text('Dây buộc'), findsOneWidget);

        // Xem theo Tháng → 1 nhóm 3 ảnh.
        await tester.tap(find.descendant(
            of: find.byType(PillSegmented), matching: find.text('Tháng')));
        await settle(tester);
        // (Ngày 1 của tháng: hôm qua thuộc tháng trước -> tách 2 nhóm.)
        if (DateTime.now().day == 1) {
          expect(find.text('2 ảnh'), findsOneWidget);
          expect(find.text('1 ảnh'), findsOneWidget);
        } else {
          expect(find.text('3 ảnh'), findsOneWidget);
        }

        // Cũ nhất trước: ô đầu tiên là ảnh hôm qua.
        await tester.tap(find.byTooltip('Mới nhất trước'));
        await settle(tester);
        expect(find.byTooltip('Cũ nhất trước'), findsOneWidget);
        final first = tester.getTopLeft(find.text('Dây buộc'));
        final second = tester.getTopLeft(find.text('Aliette'));
        expect(first.dy <= second.dy, isTrue);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('412: xem ảnh gốc toàn màn hình, lướt, tải về, đóng',
          (tester) async {
        final saved = <String>[];
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, extraOverrides: [
          photoSinkProvider.overrideWithValue((name, bytes) async {
            saved.add('$name:${bytes.length}');
          }),
        ]);
        await threePhotos(tester);
        openLibrary(tester);
        await settle(tester);

        await tester.tap(find.text('Aliette'));
        await settle(tester);
        expect(find.byType(PhotoViewer), findsOneWidget);
        expect(find.text('1 / 3'), findsOneWidget);

        await tester.tap(find.byTooltip('Ảnh sau'));
        await settle(tester);
        expect(find.text('2 / 3'), findsOneWidget);

        await tester.tap(find.byTooltip('Tải về máy'));
        await settle(tester);
        expect(saved, hasLength(1));
        expect(saved.single, endsWith(':${jpg.length}'));

        await tester.tap(find.byTooltip('Đóng (Esc)'));
        await settle(tester);
        expect(find.byType(PhotoViewer), findsNothing);
        await teardown(tester);
      });

      testWidgets('412: vuốt lên trên ảnh → thông tin mặt hàng / ca', (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        await threePhotos(tester);
        openLibrary(tester);
        await settle(tester);

        await tester.tap(find.text('Aliette'));
        await settle(tester);
        expect(find.byType(PhotoViewer), findsOneWidget);
        expect(find.text('Mặt hàng'), findsNothing);

        // Vuốt một ngón từ dưới lên giữa ảnh.
        await tester.dragFrom(const Offset(206, 600), const Offset(0, -260));
        await settle(tester);
        expect(find.text('Mặt hàng'), findsOneWidget);
        expect(find.text('Aliette'), findsWidgets);
        expect(find.text('Tồn'), findsOneWidget);

        // Đóng bảng, lướt sang ảnh ca → thông tin ca (nút Thông tin).
        await tester.tapAt(const Offset(206, 60));
        await settle(tester);
        await tester.tap(find.byTooltip('Ảnh sau'));
        await settle(tester);
        await tester.tap(find.byTooltip('Thông tin (vuốt lên)'));
        await settle(tester);
        expect(find.text('Chi phí ca'), findsWidgets);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
      testWidgets('1280: bấm ảnh mở khung chi tiết bên phải; bộ nhớ ảnh',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester);
        await threePhotos(tester);
        await goTab(tester, 'Kho');
        await tester.tap(find.descendant(
            of: find.byType(PillSegmented), matching: find.text('Thư viện')).first);
        await settle(tester);

        await tester.tap(find.text('Aliette'));
        await settle(tester);
        // Khung thông tin không còn nút Xem lớn / Tải về / X; ảnh chạm để xem lớn.
        expect(find.text('Xem lớn'), findsNothing);
        expect(find.text('Tải về máy'), findsNothing);
        expect(find.byType(PhotoViewer), findsNothing);

        await tester.tap(find.byTooltip('Nhãn, bộ nhớ ảnh'));
        await settle(tester);
        await tester.tap(find.text('Bộ nhớ ảnh'));
        await settle(tester);
        expect(find.text('Ảnh lưu trên máy'), findsOneWidget);
        expect(find.text('3 ảnh'), findsWidgets);
        expect(find.textContaining('Chưa có ảnh nào đã đẩy lên Drive'),
            findsOneWidget);
        await teardown(tester);
      });

      testWidgets('360 / 1920: lưới không tràn khi có ảnh', (tester) async {
        for (final size in const [Size(360, 780), Size(1920, 955)]) {
          await sized(tester, size);
          await pumpApp(tester);
          await threePhotos(tester);
          openLibrary(tester);
          await settle(tester);
          expect(tester.takeException(), isNull);
          await teardown(tester);
        }
      });
    });

    group('Cài đặt 3 tab (Lượt 3)', () {
      Future<void> openSettings(WidgetTester tester) async {
        Navigator.of(tester.element(find.byType(AppShell))).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
        await settle(tester);
      }

      Finder searchField() => find.descendant(
          of: find.byType(SettingsPage), matching: find.byType(TextField)).last;

      Future<void> pickTab(WidgetTester tester, String label) async {
        await tester.tap(find.descendant(
            of: find.descendant(
                of: find.byType(SettingsPage),
                matching: find.byType(PillSegmented)),
            matching: find.text(label)));
        await settle(tester);
      }

      testWidgets('360: 3 tab, bấm mục mở trang riêng, tìm không dấu',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester);
        await openSettings(tester);

        expect(find.text('Ứng dụng'), findsOneWidget);
        expect(find.text('Kết nối'), findsOneWidget);
        expect(find.text('Vườn'), findsOneWidget);
        expect(find.text('Giao diện'), findsOneWidget);
        expect(find.text('Màu giao diện'), findsNothing); // chỉ có trong trang riêng

        await tester.tap(find.text('Giao diện'));
        await settle(tester);
        expect(find.text('Màu giao diện'), findsOneWidget);
        expect(find.byTooltip('Đen trắng'), findsOneWidget); // 8 bảng phối + Tùy chỉnh
        expect(find.byTooltip('Tùy chỉnh'), findsOneWidget);
        expect(AppPalette.presets.length, 8);
        expect(AppPalette.isMono(AppPalette.byId('mono').light.accent), isTrue);
        expect(AppPalette.isMono(AppPalette.byId(null).light.accent), isFalse);
        expect(find.byType(SettingsEntryPage), findsOneWidget);
        await tester.tap(find.byType(BackButton).last);
        await settle(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(SettingsEntryPage), findsNothing);

        await pickTab(tester, 'Kết nối');
        expect(find.text('Google Sheets / Apps Script'), findsOneWidget);
        expect(find.text('Cập nhật ứng dụng'), findsOneWidget);

        // Tìm KHÔNG DẤU: "dong bo" khớp "đồng bộ" → mở sẵn ô URL.
        await tester.enterText(searchField(), 'dong bo');
        await settle(tester);
        expect(find.text('Google Sheets / Apps Script'), findsOneWidget);
        expect(find.text('Giao diện'), findsNothing);
        await tester.tap(find.text('Google Sheets / Apps Script'));
        await settle(tester);
        expect(find.text('Lưu & đồng bộ'), findsOneWidget);
        await tester.tap(find.byType(BackButton).last);
        await settle(tester);

        await tester.enterText(searchField(), 'nhac');
        await settle(tester);
        expect(find.text('Nhắc ca làm hằng ngày'), findsOneWidget);
        expect(find.text('Nhắc tưới'), findsOneWidget);

        await tester.enterText(searchField(), 'zzzz');
        await settle(tester);
        expect(find.textContaining('Không có mục nào khớp'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('Tùy chỉnh: ẩn một mục và đổi thứ tự, nhớ lại', (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        await openSettings(tester);
        expect(find.text('Định dạng'), findsOneWidget);

        await tester.tap(find.byTooltip('Tùy chỉnh mục'));
        await settle(tester);
        final row = find.widgetWithText(ListTile, 'Định dạng');
        await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
        await settle(tester);
        await tester.tap(find.text('Xong'));
        await settle(tester);
        expect(find.text('Định dạng'), findsNothing);

        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        expect(c.read(settingsLayoutProvider).hidden, contains('format'));
        final prefs = c.read(sharedPreferencesProvider);
        expect(prefs.getString('ui.settings.layout'), contains('format'));

        // Đặt lại → hiện lại.
        await tester.tap(find.byTooltip('Tùy chỉnh mục'));
        await settle(tester);
        await tester.tap(find.text('Đặt lại'));
        await settle(tester);
        await tester.tap(find.text('Xong'));
        await settle(tester);
        expect(find.text('Định dạng'), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('1280: danh mục trái, nội dung phải, đổi tab và tìm kiếm',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester);
        await openSettings(tester);
        // Mục đầu tiên mở sẵn ở khung phải.
        expect(find.text('Màu giao diện'), findsOneWidget);
        // Chọn Tùy chỉnh → hiện 5 vai trò màu để chỉnh.
        await tester.ensureVisible(find.byTooltip('Tùy chỉnh'));
        await settle(tester);
        await tester.tap(find.byTooltip('Tùy chỉnh'));
        await settle(tester);
        expect(find.text('Phân cách'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await pickTab(tester, 'Vườn');
        await tester.tap(find.widgetWithText(ListTile, 'Vụ mùa'));
        await settle(tester);
        expect(find.text('Tạo vụ mới'), findsOneWidget);

        await tester.enterText(searchField(), 'gps');
        await settle(tester);
        expect(find.widgetWithText(ListTile, 'Vị trí vườn'), findsOneWidget);
        expect(find.text('Lưu vị trí'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('Tối + 1920: các tab không tràn', (tester) async {
        for (final size in const [Size(360, 780), Size(1920, 955)]) {
          await sized(tester, size);
          await pumpApp(tester, initialPrefs: {'settings.themeMode': 2});
          await openSettings(tester);
          for (final tab in ['Kết nối', 'Vườn', 'Ứng dụng']) {
            await pickTab(tester, tab);
          }
          expect(tester.takeException(), isNull);
          await teardown(tester);
        }
      });

      testWidgets('412: lô theo sơ đồ hàng → số cây theo tuổi tính từ hàng',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        await openSettings(tester);
        await pickTab(tester, 'Vườn');
        await tester.tap(find.text('Lô / khu vực'));
        await settle(tester);
        await tester.tap(find.text('Thêm lô'));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Tên lô'), 'Lô H');
        await tester.tap(find.text('Sơ đồ hàng'));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Số hàng'), '3');
        await tester.enterText(find.widgetWithText(TextField, 'Cây/hàng'), '20');
        await tester.enterText(find.widgetWithText(TextField, 'Năm trồng'),
            '${DateTime.now().year}');
        await tester.tap(find.text('Thêm hàng'));
        await settle(tester);
        expect(find.text('Hàng 3 · 20 cây'), findsOneWidget);
        expect(find.text('60'), findsOneWidget); // Số cây = tổng các hàng
        expect(tester.takeException(), isNull);
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
        await settle(tester);
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        expect(c.read(treeCountsProvider).young, 60);
        expect(find.textContaining('3 hàng'), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('Vườn: thêm lô, đặt vị trí, thêm vụ, đếm cây theo tuổi',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester);
        await openSettings(tester);
        await pickTab(tester, 'Vườn');

        // Lô.
        await tester.tap(find.widgetWithText(ListTile, 'Lô / khu vực'));
        await settle(tester);
        await tester.tap(find.text('Thêm lô'));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Tên lô'), 'Lô B');
        await tester.enterText(find.widgetWithText(TextField, 'Diện tích'), '1,5');
        await tester.enterText(find.widgetWithText(TextField, 'Số cây'), '100');
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
        await settle(tester);
        expect(find.text('Lô B'), findsOneWidget);
        expect(find.text('1,5 ha · 100 cây'), findsOneWidget);

        // Cây theo tuổi: 100 cây kinh doanh → thêm nhóm trồng năm nay 30 cây tơ.
        await tester.tap(find.widgetWithText(ListTile, 'Số cây theo tuổi'));
        await settle(tester);
        expect(find.text('Cây kinh doanh'), findsOneWidget);
        await tester.tap(find.text('Thêm nhóm'));
        await settle(tester);
        await tester.enterText(
            find.widgetWithText(TextField, 'Năm trồng'), '${DateTime.now().year}');
        await tester.enterText(find.widgetWithText(TextField, 'Số cây'), '30');
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
        await settle(tester);
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        final counts = c.read(treeCountsProvider);
        expect(counts.young, 30);
        expect(counts.mature, 0);

        // Vị trí.
        await tester.tap(find.widgetWithText(ListTile, 'Vị trí vườn'));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Vĩ độ'), '12,6');
        await tester.enterText(find.widgetWithText(TextField, 'Kinh độ'), '108,05');
        await tester.tap(find.text('Lưu vị trí'));
        await settle(tester);
        final loc = await drive(tester, c.read(gardenLocationProvider.future));
        expect(loc.declared, isTrue);
        expect(loc.lat, closeTo(12.6, 1e-9));

        // Vụ.
        await tester.tap(find.widgetWithText(ListTile, 'Vụ mùa'));
        await settle(tester);
        await tester.tap(find.text('Tạo vụ mới'));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Tên vụ'), 'Vụ thử');
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
        await settle(tester);
        expect(find.text('Vụ thử'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('Google Sheets: lưu cấu hình cục bộ rồi đồng bộ qua máy chủ giả',
          (tester) async {
        final calls = <String>[];
        final fake = _FakeSync(calls);
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, extraOverrides: [
          syncTransportFactoryProvider.overrideWithValue((cfg) {
            calls.add('cfg:${cfg.url}');
            return fake;
          }),
        ]);
        await seed(tester);
        await openSettings(tester);
        await pickTab(tester, 'Kết nối');
        await tester.tap(find.widgetWithText(ListTile, 'Google Sheets / Apps Script'));
        await settle(tester);
        await tester.enterText(
            find.widgetWithText(TextField, 'URL Web App'), 'https://script.example/exec');
        await tester.enterText(
            find.widgetWithText(TextField, 'Mã khóa (key)'), 'khoa-thu');
        await tester.tap(find.text('Lưu & đồng bộ'));
        await settle(tester);
        await settle(tester);

        expect(calls, contains('push'));
        expect(calls, contains('pull'));
        expect(find.textContaining('Đồng bộ gần nhất'), findsOneWidget);
        // Mã khóa chỉ nằm ở khóa cục bộ sys.*, không vào hàng đợi đẩy lên.
        final db = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)))
            .read(appDatabaseProvider);
        final key = await drive(
            tester,
            (db.select(db.settings)..where((s) => s.id.equals('sys.sync.key')))
                .getSingle());
        expect(key.value, contains('khoa-thu'));
        final queue = await drive(tester, db.select(db.outbox).get());
        expect(queue.where((o) => o.rowId.startsWith('sys.')), isEmpty);
        await teardown(tester);
      });

      testWidgets('Nhắc ca: bật / tắt, đổi giờ, gửi thử thông báo', (tester) async {
        final port = _FakePort();
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, extraOverrides: [
          notificationPortProvider.overrideWithValue(port),
        ]);
        await openSettings(tester);
        await tester.tap(find.widgetWithText(ListTile, 'Nhắc ca làm hằng ngày'));
        await settle(tester);
        expect(find.text('22:00'), findsOneWidget);

        await tester.tap(find.text('Gửi thử thông báo'));
        await settle(tester);
        expect(port.shown, hasLength(1));

        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        c.read(appSettingsProvider.notifier).setDayRemindMinutes(21 * 60 + 30);
        await settle(tester);
        expect(find.text('21:30'), findsOneWidget);
        expect(c.read(sharedPreferencesProvider).getInt('ui.dayRemind.at'), 21 * 60 + 30);

        await tester.tap(find.byType(SwitchListTile).first);
        await settle(tester);
        expect(c.read(appSettingsProvider).dayRemindOn, isFalse);
        await teardown(tester);
      });
    });


    group('Cài đặt: Vườn, thanh tìm kiếm dưới (Lượt 3c)', () {
      testWidgets('Loại công việc / Nhóm phân thuốc / Nhóm vật tư nằm ở tab Vườn',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        Navigator.of(tester.element(find.byType(AppShell))).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
        await settle(tester);

        expect(find.text('Loại công việc'), findsNothing); // tab Ứng dụng
        await tester.tap(find.descendant(
            of: find.descendant(
                of: find.byType(SettingsPage),
                matching: find.byType(PillSegmented)),
            matching: find.text('Vườn')));
        await settle(tester);
        for (final l in ['Loại công việc', 'Nhóm phân thuốc', 'Nhóm vật tư']) {
          expect(find.text(l), findsOneWidget);
        }

        // Ô tìm kiếm gọn nằm dưới màn hình, không còn nút Home.
        final searchY = tester
            .getCenter(find.ancestor(
                of: find.text('Nhập để tìm'), matching: find.byType(TextField)))
            .dy;
        expect(searchY, greaterThan(800));
        expect(find.byTooltip('Về màn hình ứng dụng'), findsNothing);

        // Mở "Nhóm phân thuốc": có 3 nhóm hệ thống có khóa.
        await tester.tap(find.text('Nhóm phân thuốc'));
        await settle(tester);
        expect(find.text('Thuốc BVTV'), findsOneWidget);
        expect(find.byIcon(Icons.lock_outline_rounded), findsNWidgets(3));

        // Back → đóng nhóm, Back lần nữa → quay về app.
        await tester.binding.handlePopRoute();
        await settle(tester);
        await tester.binding.handlePopRoute();
        await settle(tester);
        await settle(tester);
        expect(find.byType(SettingsPage), findsNothing);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
    });
    group('Thêm ca làm (Lượt 3b)', () {
      ProviderContainer cont(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));

      Future<void> openForm(WidgetTester tester) async {
        await tester.tap(find.byType(QuickAddButton));
        await settle(tester);
        expect(find.text('Thêm ca làm'), findsOneWidget);
      }

      for (final (name, size) in [
        ('360', const Size(360, 780)),
        ('1280', const Size(1280, 800)),
      ]) {
        testWidgets('$name: tên ca ở đầu, giai đoạn dạng danh sách, loại việc 3 cột',
            (tester) async {
          await sized(tester, size);
          await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
          await openForm(tester);

          final nameY = tester.getTopLeft(find.widgetWithText(TextField, 'Tên ca làm')).dy;
          final stageY = tester.getTopLeft(find.byType(DropdownButtonFormField<GrowthStage?>)).dy;
          final titleY = tester.getTopLeft(find.text('Thêm ca làm')).dy;
          expect(titleY < nameY && nameY < stageY, isTrue);
          expect(find.widgetWithText(ChoiceChip, 'Nuôi trái'), findsNothing);

          // Loại công việc: 3 chip mỗi hàng, cùng bề rộng, chữ nhỏ.
          final chips = find.byType(FilterChip);
          final p = [for (var i = 0; i < 4; i++) tester.getTopLeft(chips.at(i))];
          expect(p[0].dy, p[1].dy);
          expect(p[1].dy, p[2].dy);
          expect(p[3].dy, greaterThan(p[2].dy));
          expect(p[3].dx, p[0].dx);
          expect(tester.getSize(chips.at(0)).width,
              closeTo(tester.getSize(chips.at(1)).width, 0.5));
          expect(tester.takeException(), isNull);
          await teardown(tester);
        });
      }

      testWidgets('6 loại việc gần đây + Xem thêm; Thêm lô thì chọn luôn lô mới',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        final last = WorkType.values.last;
        await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: [last],
                date: DateTime.now(),
                status: ShiftStatus.planned)));
        await settle(tester);
        await openForm(tester);
        final chips = find.byType(FilterChip);
        expect(chips, findsNWidgets(6)); // chưa có lô nào
        expect(find.widgetWithText(FilterChip, last.display), findsOneWidget);
        final more = find.textContaining('Xem thêm');
        await tester.ensureVisible(more);
        await settle(tester);
        await tester.tap(more);
        await settle(tester);
        expect(chips.evaluate().length, greaterThan(6));

        final add = find.widgetWithText(ActionChip, 'Thêm lô');
        await tester.ensureVisible(add);
        await settle(tester);
        await tester.tap(add);
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Tên lô'), 'Lô Mới');
        await settle(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu').last);
        await settle(tester);
        final chip = find.widgetWithText(FilterChip, 'Lô Mới');
        expect(tester.widget<FilterChip>(chip).selected, isTrue);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('dòng vật tư: đã có số lượng thì gọn một dòng, chạm để sửa, xong thu lại',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        final item = await drive(
            tester,
            c.read(stockRepositoryProvider).createItem(
                kind: StockKind.pesticide,
                name: 'Amino Acid',
                unit: 'chai 500ml loại to',
                initialQty: 12,
                initialPrice: 1000));
        final id = await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now(),
                status: ShiftStatus.planned,
                materials: [MaterialInput(itemId: item, qty: 1.5)])));
        await settle(tester);
        showShiftForm(tester.element(find.byType(DiaryPage)), shiftId: id);
        await settle(tester);
        final field = find.widgetWithText(TextField, 'Số lượng');
        final line = find.text('1,5 chai 500ml loại to');
        expect(field, findsNothing);
        await tester.ensureVisible(line);
        await settle(tester);
        await tester.tap(line);
        await settle(tester);
        expect(field, findsOneWidget);
        expect(find.text('Tồn 12 chai 500ml loại to'), findsOneWidget);
        // Trống thì chưa thu lại.
        await tester.enterText(field, '');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        expect(field, findsOneWidget);
        await tester.enterText(field, '22,5');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        expect(field, findsNothing);
        expect(find.text('22,5 chai 500ml loại to'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('form ca: bấm giữ dòng phân thuốc rồi kéo để đổi thứ tự pha',
          (tester) async {
        await sized(tester, const Size(390, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        final ids = <String>[];
        for (final n in ['Thuốc Một', 'Thuốc Hai', 'Thuốc Ba']) {
          ids.add(await drive(
              tester,
              c.read(stockRepositoryProvider).createItem(
                  kind: StockKind.pesticide,
                  name: n,
                  unit: 'chai',
                  initialQty: 12,
                  initialPrice: 1000)));
        }
        final id = await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now(),
                status: ShiftStatus.planned,
                materials: [
                  for (final i in ids) MaterialInput(itemId: i, qty: 1)
                ])));
        await settle(tester);
        showShiftForm(tester.element(find.byType(DiaryPage)), shiftId: id);
        await settle(tester);
        final last = find.text('Thuốc Ba').last;
        await tester.ensureVisible(last);
        await settle(tester);
        double y(String t) => tester.getCenter(find.text(t).last).dy;
        expect(y('Thuốc Một') < y('Thuốc Hai'), isTrue);
        final g = await tester.startGesture(tester.getCenter(last));
        await tester.pump(const Duration(milliseconds: 700));
        for (var i = 0; i < 6; i++) {
          await g.moveBy(const Offset(0, -22));
          await tester.pump(const Duration(milliseconds: 60));
        }
        await g.up();
        await settle(tester);
        expect(y('Thuốc Ba') < y('Thuốc Một'), isTrue);
        expect(find.widgetWithText(TextField, 'Số lượng'), findsNothing);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('loại việc tự thêm hiện trong form; chọn Mưa → nhãn cạnh tên ca',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        await drive(
            tester,
            c.read(settingsRepositoryProvider).set(
                'app.workTypes',
                const WorkTypeConfig()
                    .add('Phun xịt cỏ')
                    .toggleHidden('danh_co')
                    .toJsonString()));
        await settle(tester);
        await openForm(tester);
        final more = find.textContaining('Xem thêm');
        await tester.ensureVisible(more);
        await settle(tester);
        await tester.tap(more);
        await settle(tester);
        expect(find.widgetWithText(FilterChip, 'Phun xịt cỏ'), findsOneWidget);
        expect(find.widgetWithText(FilterChip, 'Đánh cỏ'), findsNothing); // đã ẩn

        await tester.ensureVisible(find.widgetWithText(FilterChip, 'Phun xịt cỏ'));
        await tester.tap(find.widgetWithText(FilterChip, 'Phun xịt cỏ'));
        await settle(tester);
        await tester.ensureVisible(find.widgetWithText(FilterChip, 'Tưới'));
        await tester.tap(find.widgetWithText(FilterChip, 'Tưới'));
        await settle(tester);

        // Thời tiết: mặc định tự động; chọn Mưa.
        final weather = find.byType(DropdownButtonFormField<ShiftWeather?>);
        await tester.ensureVisible(weather);
        expect(find.text('Tự động (Open-Meteo)'), findsOneWidget);
        await tester.tap(weather);
        await settle(tester);
        await tester.tap(find.text('Mưa').last);
        await settle(tester);
        expect(find.byIcon(Icons.water_drop_outlined), findsWidgets);

        await tester.tap(find.widgetWithText(FilledButton, 'Thêm ca'));
        await settle(tester);
        final shifts = c.read(shiftsProvider);
        expect(shifts, hasLength(1));
        expect(shifts.single.workCodes, containsAll(['tuoi', 'x_phun_xit_co']));
        expect(shifts.single.weather, 'Mưa');
        expect(shifts.single.rainTag, ShiftWeather.rain);
        await teardown(tester);
      });

      testWidgets('ô ca hiện nhãn Mưa cạnh tên ca', (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now(),
                status: ShiftStatus.planned,
                weather: 'Mưa')));
        await settle(tester);
        await tester.tap(find.text('Ca làm'));
        await settle(tester);
        expect(
            find.descendant(
                of: find.byType(ShiftTile), matching: find.text('Mưa')),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });
    });

    group('Chi tiết ca: bản nháp, Lưu / Đóng (Lượt 3c)', () {
      ProviderContainer cont(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));

      Future<void> openPane(WidgetTester tester, String id) async {
        cont(tester)
            .read(openDetailsProvider.notifier)
            .open(AppTab.diary, DetailRef.shift(id));
        await settle(tester);
      }

      Future<ShiftStatus> statusOf(WidgetTester tester, String id) async =>
          (await drive(tester,
                  (db.select(db.shifts)..where((s) => s.id.equals(id))).getSingle()))
              .status;

      testWidgets('đổi trạng thái chỉ là nháp; Lưu ghi và ở lại; Đóng bỏ nháp',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        final id = await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now(),
                status: ShiftStatus.planned)));
        await goTab(tester, 'Nhật ký');
        await openPane(tester, id);

        // Nút Lưu chưa bật khi chưa đổi gì.
        expect(find.byTooltip('Lưu'), findsNothing);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Đang làm'));
        await settle(tester);
        expect(find.byTooltip('Lưu'), findsOneWidget);
        expect(await statusOf(tester, id), ShiftStatus.planned); // chưa ghi

        await tester.tap(find.byTooltip('Lưu'));
        await settle(tester);
        expect(await statusOf(tester, id), ShiftStatus.inProgress);
        // Vẫn ở lại trang chi tiết; nút Lưu tắt lại.
        expect(find.byTooltip('Đóng (không lưu)'), findsOneWidget);
        expect(find.byTooltip('Lưu'), findsNothing);
        expect(find.text('Đã lưu ca "Tưới"'), findsOneWidget);

        // Đổi nháp rồi Đóng → không lưu, khung chi tiết đóng.
        await tester.tap(find.widgetWithText(OutlinedButton, 'Đã làm'));
        await settle(tester);
        await tester.tap(find.byTooltip('Đóng (không lưu)'));
        await settle(tester);
        expect(await statusOf(tester, id), ShiftStatus.inProgress);
        expect(find.byTooltip('Lưu'), findsNothing);
        await teardown(tester);
      });

      testWidgets('ca thứ 2: dùng phần còn lại ẩn danh sách; pha thêm sửa số lượng',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        final itemId = await drive(
            tester,
            c.read(stockRepositoryProvider).createItem(
                kind: StockKind.pesticide,
                name: 'Hoạt chất X',
                unit: 'chai',
                initialQty: 50,
                initialPrice: 1000));
        await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                  workTypes: const [WorkType.phunLa],
                  date: DateTime.now().subtract(const Duration(days: 1)),
                  days: 2,
                  status: ShiftStatus.planned,
                  materials: [MaterialInput(itemId: itemId, qty: 2)],
                )));
        await settle(tester);
        final second = c
            .read(shiftsProvider)
            .firstWhere((s) => (s.series?.i ?? 0) == 2);
        await goTab(tester, 'Nhật ký');
        await openPane(tester, second.id);

        // Mặc định: liệt kê vật tư (chỉ đọc).
        expect(find.text('Hoạt chất X'), findsOneWidget);
        expect(find.text('Pha thêm'), findsNothing);

        // Dùng phần còn lại → hiện thêm công tắc Pha thêm.
        await tester.tap(find.text('Dùng phân thuốc còn lại của ca trước'));
        await settle(tester);
        final moreSwitch = find.widgetWithText(SwitchListTile, 'Pha thêm');
        expect(moreSwitch, findsOneWidget);
        // Tắt Pha thêm → ẩn danh sách, chỉ còn dòng "Dùng phân thuốc còn lại…".
        if (tester.widget<SwitchListTile>(moreSwitch).value) {
          await tester.tap(moreSwitch);
          await settle(tester);
        }
        expect(find.text('Hoạt chất X'), findsNothing);
        expect(find.text('Dùng phân thuốc còn lại của ca trước'), findsNWidgets(2));

        // Bật Pha thêm → sửa số lượng → Lưu.
        await tester.tap(moreSwitch);
        await settle(tester);
        expect(find.text('Hoạt chất X'), findsOneWidget);        final field = find.descendant(
            of: find.byType(Card), matching: find.widgetWithText(TextField, '2'));
        await tester.enterText(field.first, '3');
        await settle(tester);
        await tester.tap(find.byTooltip('Lưu'));
        await settle(tester);
        final rows = await drive(
            tester,
            (db.select(db.shiftItems)
                  ..where((m) => m.shiftId.equals(second.id))
                  ..where((m) => m.deleted.equals(false)))
                .get());
        expect(rows.single.qty, 3);
        final ser = c.read(shiftsProvider).firstWhere((s) => s.id == second.id).series!;
        expect(ser.useLeft, isTrue);
        expect(ser.more, isTrue);
        await teardown(tester);
      });
    });

    group('Lượt 4a: chi tiết ca, thanh công cụ', () {
      ProviderContainer cont(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));

      testWidgets('ca tương lai vẫn hiện đủ 4 nút trạng thái; menu xếp dọc, bấm lần nữa đóng',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        final id = await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now().add(const Duration(days: 2)),
                status: ShiftStatus.planned)));
        await goTab(tester, 'Nhật ký');
        c.read(openDetailsProvider.notifier).open(AppTab.diary, DetailRef.shift(id));
        await settle(tester);
        for (final s in ['Chưa làm', 'Đang làm', 'Đã làm', 'Kết thúc']) {
          expect(find.textContaining(s), findsWidgets, reason: s);
        }
        // Ca tương lai: Đang làm / Đã làm bị khóa.
        expect(
            tester
                .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Đang làm'))
                .onPressed,
            isNull);

        await tester.tap(find.byTooltip('Menu'));
        await settle(tester);
        final y = [
          for (final l in ['Công thức', 'Nhân bản', 'Lưu mẫu', 'Sửa', 'Xóa'])
            tester.getCenter(find.text(l).last).dy
        ];
        for (var i = 1; i < y.length; i++) {
          expect(y[i], greaterThan(y[i - 1]), reason: 'xếp dọc');
        }
        await tester.tap(find.byTooltip('Menu'));
        await settle(tester);
        expect(find.text('Nhân bản'), findsNothing);

        // Bấm Sửa → form phủ lên, ba nút nổi ẩn đi.
        await tester.tap(find.byTooltip('Menu'));
        await settle(tester);
        await tester.tap(find.text('Sửa').last);
        await settle(tester);
        expect(find.byTooltip('Đóng (không lưu)'), findsNothing);
        await teardown(tester);
      });

      testWidgets('nút Dư thuốc / Dư vật tư theo loại có trong ca; cả hai thì hai nút',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        Future<String> item(StockKind k, String name) => drive(
            tester,
            c.read(stockRepositoryProvider).createItem(
                kind: k,
                name: name,
                unit: 'cái',
                initialQty: 50,
                initialPrice: 1000));
        final drug = await item(StockKind.pesticide, 'Thuốc X');
        final bag = await item(StockKind.supply, 'Bao Y');
        Future<String> shift(List<String> ids) => drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                  workTypes: const [WorkType.phunLa],
                  date: DateTime.now(),
                  status: ShiftStatus.done,
                  materials: [
                    for (final i in ids) MaterialInput(itemId: i, qty: 2)
                  ],
                )));
        final a = await shift([drug]);
        final b = await shift([bag]);
        final both = await shift([drug, bag]);
        await goTab(tester, 'Nhật ký');
        Future<void> expectLeft(String id, List<String> labels) async {
          c.read(openDetailsProvider.notifier).open(AppTab.diary, DetailRef.shift(id));
          await settle(tester);
          for (final l in ['Dư thuốc', 'Dư phân thuốc', 'Dư vật tư']) {
            expect(find.widgetWithText(OutlinedButton, l),
                labels.contains(l) ? findsOneWidget : findsNothing,
                reason: '$l / $labels');
          }
        }

        await expectLeft(a, ['Dư thuốc']);
        await expectLeft(b, ['Dư vật tư']);
        await expectLeft(both, ['Dư phân thuốc', 'Dư vật tư']);
        // Đã mang phân thuốc sang ca sau → chỉ còn nút Dư vật tư, bấm là thêm
        // vào chính ca đó.
        final next = await drive(
            tester,
            c
                .read(shiftRepositoryProvider)
                .continueLeftover(both, kind: StockKind.pesticide));
        await settle(tester);
        await expectLeft(both, ['Dư vật tư']);
        await tester.tap(find.widgetWithText(OutlinedButton, 'Dư vật tư'));
        await settle(tester);
        expect(
            (await drive(tester, c.read(shiftRepositoryProvider).materials(next)))
                .length,
            2);
        await expectLeft(both, []);
        await expectLeft(next, ['Dư phân thuốc', 'Dư vật tư']);
        expect(find.text('Dùng phân thuốc, vật tư còn lại của ca trước'), findsWidgets);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('bật Dùng phân thuốc còn lại: Pha thêm mặc định tắt', (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = cont(tester);
        await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                  workTypes: const [WorkType.phunLa],
                  date: DateTime.now().subtract(const Duration(days: 1)),
                  days: 2,
                  status: ShiftStatus.planned,
                )));
        await settle(tester);
        final second =
            c.read(shiftsProvider).firstWhere((s) => (s.series?.i ?? 0) == 2);
        await goTab(tester, 'Nhật ký');
        c.read(openDetailsProvider.notifier).open(AppTab.diary, DetailRef.shift(second.id));
        await settle(tester);
        await tester.tap(find.text('Dùng phân thuốc còn lại của ca trước'));
        await settle(tester);
        expect(
            tester
                .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Pha thêm'))
                .value,
            isFalse);
        await teardown(tester);
      });

      testWidgets('thanh công cụ: Nhắc lại, Lịch sử, Cài đặt; Cẩm nang / Công thức ẩn; giữ lâu đổi vị trí',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        expect(find.byTooltip('Nhắc lại'), findsOneWidget);
        expect(find.byTooltip('Hoàn tác'), findsNothing);
        expect(find.byTooltip('Cẩm nang'), findsNothing);
        expect(find.byTooltip('Công thức'), findsNothing);
        expect(find.byTooltip('Kỷ niệm'), findsNothing);
        // Giữ rồi kéo sang phải: Lịch sử đổi chỗ với nút kế bên, không mở hộp.
        final g = await tester.startGesture(tester.getCenter(find.byTooltip('Lịch sử')));
        await tester.pump(const Duration(milliseconds: 700));
        await g.moveBy(const Offset(60, 0));
        await tester.pump();
        await g.up();
        await settle(tester);
        expect(find.text('Sắp xếp thanh công cụ'), findsNothing);
        final order = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)))
            .read(appSettingsProvider)
            .toolOrder;
        expect(order.indexOf('history'), greaterThan(order.indexOf('remind')));
        await tester.tap(find.byTooltip('Lịch sử'));
        await settle(tester);
        expect(find.text('Việc gần nhất'), findsWidgets);
        await teardown(tester);
      });

      testWidgets('Bấm thông báo: nhắc hằng ngày mở bảng cập nhật, nhắc ca mở chi tiết ca',
          (tester) async {
        final port = _FakePort();
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, notifications: true, extraOverrides: [
          notificationPortProvider.overrideWithValue(port),
        ]);
        final c = cont(tester);
        final id = await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now().add(const Duration(days: 1)),
                status: ShiftStatus.planned)));
        await settle(tester);
        // Thông báo của ca mang đường dẫn tới đúng ca đó.
        expect(port.links.values, contains(AppLink.shift(id)));

        port.tapped.add(AppLink.remind);
        await settle(tester);
        expect(find.byType(DayReminderSheet), findsOneWidget);
        // Bấm lại khi bảng đang mở: không chồng thêm bảng.
        port.tapped.add(AppLink.remind);
        await settle(tester);
        expect(find.byType(DayReminderSheet), findsOneWidget);

        // Bấm thông báo của ca: đóng bảng, mở chi tiết ca.
        port.tapped.add(AppLink.shift(id));
        await settle(tester);
        expect(find.byType(DayReminderSheet), findsNothing);
        expect(find.byType(ShiftDetail), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('Bấm nhãn trạng thái trên ô ca: chuyển lần lượt, không mở chi tiết',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester);
        final c = cont(tester);
        final repo = c.read(shiftRepositoryProvider);
        final id = await drive(
            tester,
            repo.create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now(),
                status: ShiftStatus.planned)));
        await drive(
            tester,
            repo.create(ShiftInput(
                workTypes: const [WorkType.danhCo],
                date: DateTime.now().add(const Duration(days: 1)),
                status: ShiftStatus.planned)));
        c.read(navControllerProvider).goTo(AppTab.diary);
        await settle(tester);
        Finder chip(String shiftId) => find.descendant(
            of: find.byWidgetPredicate(
                (w) => w is ShiftTile && w.shift.id == shiftId),
            matching: find.byType(StatusChip));
        ShiftStatus now() =>
            c.read(shiftsProvider).firstWhere((s) => s.id == id).status;

        for (final want in [
          ShiftStatus.inProgress,
          ShiftStatus.done,
          ShiftStatus.planned,
        ]) {
          await tester.ensureVisible(chip(id).first);
          await settle(tester);
          await tester.tap(chip(id).hitTestable().first);
          await settle(tester);
          expect(now(), want);
          expect(find.byType(ShiftDetail), findsNothing);
        }

        // Bấm ngay sang ca khác (ô vừa trượt vào chỗ cũ): bỏ qua.
        final other = await drive(
            tester,
            repo.create(ShiftInput(
                workTypes: const [WorkType.tiaCanh],
                date: DateTime.now(),
                status: ShiftStatus.planned)));
        await settle(tester);
        ShiftStatus otherNow() =>
            c.read(shiftsProvider).firstWhere((s) => s.id == other).status;
        void press(String shiftId) => tester
            .widget<InkWell>(find
                .ancestor(of: chip(shiftId).first, matching: find.byType(InkWell))
                .first)
            .onTap!();
        press(id);
        press(other);
        await settle(tester);
        expect(now(), ShiftStatus.inProgress);
        expect(otherNow(), ShiftStatus.planned);
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 1100)));
        press(other);
        await settle(tester);
        expect(otherNow(), ShiftStatus.inProgress);

        // Ca ngày mai: giữ Chưa làm.
        final tomorrow =
            c.read(shiftsProvider).firstWhere((s) => s.id != id && s.id != other).id;
        if (chip(tomorrow).evaluate().isNotEmpty) {
          await tester.ensureVisible(chip(tomorrow).first);
          await settle(tester);
          await tester.tap(chip(tomorrow).hitTestable().first);
          await settle(tester);
        }
        expect(c.read(shiftsProvider).firstWhere((s) => s.id == tomorrow).status,
            ShiftStatus.planned);
        await teardown(tester);
      });

      testWidgets('Mở app bằng thông báo khi app đang tắt', (tester) async {
        final port = _FakePort()..launchedBy = AppLink.remind;
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, notifications: true, extraOverrides: [
          notificationPortProvider.overrideWithValue(port),
        ]);
        await settle(tester);
        expect(find.byType(DayReminderSheet), findsOneWidget);
        await tester.tap(find.text('Xong'));
        await settle(tester);
        expect(find.byType(DayReminderSheet), findsNothing);
        await teardown(tester);
      });

      testWidgets('Nhắc lại: chọn ca cũ + ngày → ca Chưa làm mới và thông báo hẹn',
          (tester) async {
        final port = _FakePort();
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, extraOverrides: [
          notificationPortProvider.overrideWithValue(port),
        ]);
        final c = cont(tester);
        await drive(
            tester,
            c.read(shiftRepositoryProvider).create(ShiftInput(
                workTypes: const [WorkType.tuoi],
                date: DateTime.now().subtract(const Duration(days: 3)),
                status: ShiftStatus.done)));
        final before = c.read(shiftsProvider).length;
        await tester.tap(find.byTooltip('Nhắc lại'));
        await settle(tester);
        await tester.tap(find.widgetWithText(ListTile, 'Tưới').first);
        await settle(tester);
        await tester.tap(find.textContaining('Hẹn nhắc'));
        await settle(tester);
        expect(c.read(shiftsProvider).length, before + 1);
        expect(port.once, isNotEmpty);
        await teardown(tester);
      });
    });
    group('Lượt 4b: điều hướng, Hôm nay, Cài đặt', () {
      ProviderContainer cont(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));

      testWidgets('Cài đặt: kiểu ngày, xóa dữ liệu mẫu chỉ xóa phần mẫu', (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        final c = cont(tester);
        final plots = c.read(gardenRepositoryProvider);
        await drive(tester, plots.savePlot(name: 'Lô riêng', areaHa: 1, treeCount: 10));
        await drive(tester, c.read(demoSeederProvider).run());
        final seeder = c.read(demoSeederProvider);
        expect(await drive(tester, seeder.countDemoRows()), greaterThan(10));
        final removed = await drive(tester, seeder.clear());
        expect(removed, greaterThan(10));
        expect(await drive(tester, seeder.countDemoRows()), 0);
        // Dữ liệu tự nhập vẫn còn.
        final live = await drive(
            tester,
            (c.read(appDatabaseProvider).select(c.read(appDatabaseProvider).plots)
                  ..where((p) => p.deleted.equals(false)))
                .get());
        expect(live.map((p) => p.name), ['Lô riêng']);
        await teardown(tester);
      });

      test('kiểu ngày tùy chỉnh', () {
        final d = DateTime(2026, 11, 3);
        expect(VnFormat.styled(d, 'dmy'), '03/11/2026');
        expect(VnFormat.styled(d, 'dmy-'), '03-11-2026');
        expect(VnFormat.styled(d, 'ymd'), '2026-11-03');
        expect(VnFormat.styled(d, 'dm'), '03/11');
        expect(VnFormat.styled(d, 'dmyy'), '3/11/26');
      });

      testWidgets('Hôm nay: icon theo thời tiết ban ngày, trăng ban đêm', (tester) async {
        expect(skyKindFor(DateTime(2026, 11, 30, 10), 0, 30), SkyKind.sunny);
        expect(skyKindFor(DateTime(2026, 11, 30, 10), 5, 30), SkyKind.rain);
        expect(skyKindFor(DateTime(2026, 11, 30, 10), 30, 30), SkyKind.storm);
        expect(skyKindFor(DateTime(2026, 11, 30, 21), 0, 30), SkyKind.moon);
        expect(moonPhaseOf(15), closeTo(0.47, 0.03));
      });
    });
    group('Lượt 4c: thanh lọc các trang', () {
      ProviderContainer cont(WidgetTester tester) =>
          ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
      const phone = Size(412, 915);

      testWidgets('thanh nổi: cuộn ẩn thanh KHÔNG đổi vùng cuộn; nội dung có đệm đáy',
          (tester) async {
        await sized(tester, phone);
        // Tắt ẩn tên trang (Cài đặt › Điều hướng) → chỉ thanh nổi ẩn, vùng cuộn giữ nguyên.
        await pumpApp(tester,
            initialPrefs: {'ui.view.tab': 1, 'ui.hideHeader': false});
        await drive(tester, cont(tester).read(demoSeederProvider).run());
        await settle(tester);
        final list = find
            .descendant(of: find.byType(DiaryPage), matching: find.byType(Scrollable))
            .first;
        final before = tester.getSize(list);
        final visible = cont(tester).read(barsVisibleProvider);
        await tester.drag(list, const Offset(0, -400));
        await settle(tester);
        expect(visible.value, isFalse);
        // Vùng cuộn giữ nguyên kích thước → không giật khi kéo nhanh tới cuối.
        expect(tester.getSize(list), before);
        await tester.drag(list, const Offset(0, 160));
        await settle(tester);
        expect(visible.value, isTrue);
        await teardown(tester);
      });

      testWidgets('Xem & xếp 360: các nút xếp một hàng, cao bằng nhau kể cả nút đang chọn',
          (tester) async {
        await sized(tester, const Size(360, 780));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 2});
        await settle(tester);
        await tester.tap(find.byTooltip('Xem & xếp'));
        await settle(tester);
        final sheet = find.byType(BottomSheet);
        for (final pick in [StockSort.values.last, StockSort.values.first]) {
          await tester.tap(find.descendant(
              of: sheet, matching: find.text(pick.label)).last);
          await settle(tester);
          expect(cont(tester).read(stockViewProvider).sort, pick);
          final rects = [
            for (final s in StockSort.values)
              tester.getRect(find
                  .ancestor(
                      of: find.descendant(
                          of: sheet, matching: find.text(s.label)),
                      matching: find.byType(InkWell))
                  .first),
          ];
          for (final r in rects) {
            expect(r.top, closeTo(rects.first.top, 0.5));
            expect(r.height, closeTo(rects.first.height, 0.5));
            expect(r.right, lessThanOrEqualTo(360 - 16));
          }
        }
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('Điện thoại, màn dọc 800: thanh chức năng như cũ, không có cụm nút nổi',
          (tester) async {
        for (final size in const [Size(360, 780), Size(800, 1280)]) {
          await sized(tester, size);
          await pumpApp(tester, initialPrefs: {'ui.view.tab': 2, 'ui.view.stock.kind': 2});
          await settle(tester);
          expect(find.byType(FloatSegments), findsNothing);
          expect(find.byTooltip('Nhãn, bộ nhớ ảnh'), findsNothing);
          // Nguồn ảnh: 4 nút bằng nhau, nằm trên hàng Ngày / Tuần / Tháng.
          final chip = find.widgetWithText(ChoiceChip, 'Phân thuốc');
          final w0 = tester.getSize(chip).width;
          expect(tester.getSize(find.widgetWithText(ChoiceChip, 'Vật tư')).width,
              closeTo(w0, 1));
          await tester.tap(chip);
          await settle(tester);
          expect(tester.getSize(chip).width, w0);
          expect(tester.getCenter(find.text('Ngày')).dy,
              greaterThan(tester.getCenter(chip).dy));
          expect(find.byTooltip('Bộ nhớ ảnh'), findsOneWidget);

          goToSubTab(cont(tester).read, AppTab.inventory, InventorySub.pesticide);
          await settle(tester);
          expect(find.byTooltip('Tìm mặt hàng'), findsOneWidget);
          expect(find.byType(FloatButton), findsOneWidget); // chỉ Tìm kiếm
          expect(find.byTooltip('Xem & xếp'), findsOneWidget);

          for (final tab in [AppTab.diary, AppTab.stats]) {
            cont(tester).read(navControllerProvider).goTo(tab);
            await settle(tester);
            expect(find.byType(FloatSegments), findsNothing);
            expect(find.byType(FloatButton), findsNothing);
          }
          expect(tester.takeException(), isNull);
          await teardown(tester);
        }
      });

      testWidgets('Thư viện 1280: nguồn, kỳ, xếp nổi một hàng đúng chỗ nút Tìm kiếm của Kho',
          (tester) async {
        await sized(tester, const Size(1280, 800));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 2, 'ui.iconStrip': true});
        await settle(tester);
        final search = tester.getRect(find.byTooltip('Tìm mặt hàng'));
        goToSubTab(cont(tester).read, AppTab.inventory, InventorySub.library);
        await settle(tester);
        final segs = find.byType(FloatSegments);
        expect(segs, findsNWidgets(2));
        expect(tester.getRect(segs.first).left, closeTo(search.left, 1));
        for (final f in [segs.first, segs.last, find.byTooltip('Mới nhất trước')]) {
          expect(tester.getCenter(f).dy, closeTo(search.center.dy, 1));
        }
        for (final k in ['Tất cả', 'Phân thuốc', 'Vật tư', 'Ca làm']) {
          expect(find.descendant(of: segs.first, matching: find.text(k)),
              findsOneWidget);
        }
        await tester.tap(find.descendant(of: segs.first, matching: find.text('Vật tư')));
        await settle(tester);
        expect(tester.widget<FloatSegments>(segs.first).index, 2);
        expect(tester.takeException(), isNull);
        await teardown(tester);
      });

      testWidgets('Nhật ký › Tuần: tiêu đề đủ, ẩn ngày không có ca; bấm lại Tuần chọn ngày đầu', (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        await settle(tester);
        final week = find.descendant(
            of: find.byType(PillSegmented), matching: find.text('Tuần'));
        await tester.tap(week);
        await settle(tester);
        // Đang ở Tuần thì lần bấm này mở chọn ngày đầu → đóng lại.
        if (find.byType(AppDatePickerDialog).evaluate().isNotEmpty) {
          await tester.tapAt(const Offset(5, 5));
          await settle(tester);
        }
        expect(find.byType(AppDatePickerDialog), findsNothing);
        // Bấm lại Tuần (đang chọn) → hộp chọn ngày đầu.
        await tester.tap(week);
        await settle(tester);
        expect(find.byType(AppDatePickerDialog), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await settle(tester);
        expect(find.textContaining('đã làm'), findsWidgets);
        int cards() => find.textContaining('Không có ca.').evaluate().length;
        final before = cards();
        expect(before, greaterThan(0));
        await tester.tap(find.byTooltip('Ẩn ngày không có ca'));
        await settle(tester);
        expect(cards(), 0);
        expect(find.byTooltip('Hiện ngày không có ca'), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('Thống kê: 3 tab cùng một thanh Ngày/Tuần/Tháng/Vụ (không Tùy chỉnh)',
          (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 3});
        await settle(tester);
        Size? size;
        final chips = find.descendant(
            of: find.byType(PeriodBar), matching: find.byType(InkWell));
        for (final t in ['Việc', 'Tổng chi', 'Tổng kết']) {
          await tester.tap(find.descendant(
              of: find.byType(StatsPage), matching: find.text(t)));
          await settle(tester);
          expect(chips, findsNWidgets(4)); // Ngày / Tuần / Tháng / Vụ
          expect(find.widgetWithText(ChoiceChip, 'Tùy chỉnh'), findsNothing);
          expect(find.byTooltip('Kỳ trước'), findsNothing);
          expect(find.text('Tổng kết mùa'), findsNothing);
          final s = tester.getSize(find.byType(PeriodBar));
          size ??= s;
          expect(s, size);
          expect(s.width, phone.width);
        }
        // Bấm lần 1: chuyển kỳ; kỳ giữ nguyên khi đổi tab.
        await tester.tap(find.descendant(of: find.byType(PeriodBar), matching: find.text('Tuần')));
        await settle(tester);
        expect(find.byType(AppDatePickerDialog), findsNothing);
        await tester.tap(find.descendant(
            of: find.byType(StatsPage), matching: find.text('Việc')));
        await settle(tester);
        expect(cont(tester).read(moneyPeriodProvider).kind, MoneyPeriodKind.week);
        // Bấm lần 2 (nút đang chọn "Tuần này") → chọn ngày đầu.
        await tester.tap(find.descendant(of: find.byType(PeriodBar), matching: find.text('Tuần này')));
        await settle(tester);
        expect(find.byType(AppDatePickerDialog), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('Tiền: một hàng Tuần/Tháng/Vụ; bấm lại Vụ mở danh sách vụ', (tester) async {
        await sized(tester, phone);
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 3, 'ui.view.stats': 0});
        await settle(tester);
        final c = cont(tester);
        final garden = c.read(gardenRepositoryProvider);
        await drive(tester, garden.saveSeason(name: 'Vụ A', start: DateTime(2024, 6, 1), end: DateTime(2025, 5, 31)));
        await drive(tester, garden.saveSeason(name: 'Vụ B', start: DateTime(2025, 6, 1)));
        await settle(tester);
        expect(find.byTooltip('Kỳ trước'), findsNothing);
        await tester.tap(find.descendant(of: find.byType(PeriodBar), matching: find.text('Vụ')));
        await settle(tester);
        expect(c.read(moneyPeriodProvider).kind, MoneyPeriodKind.season);
        await tester.tap(find.descendant(
            of: find.byType(PeriodBar), matching: find.byType(InkWell)).last);
        await settle(tester);
        expect(find.text('Chọn vụ'), findsOneWidget);
        final seasons = c.read(moneySeasonsProvider);
        expect(seasons, hasLength(2));
        await tester.tap(find.text(seasons[1].name).last);
        await settle(tester);
        expect(c.read(moneyPeriodProvider).season, 1);
        expect(c.read(moneySpanProvider).label, seasons[1].name);
        await teardown(tester);
      });
      testWidgets('Cài đặt: bấm giữ rồi kéo thẻ để đổi vị trí', (tester) async {
        await sized(tester, phone);
        await pumpApp(tester);
        Navigator.of(tester.element(find.byType(AppShell))).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
        await settle(tester);
        final first = find.text('Giao diện');
        final g = await tester.startGesture(tester.getCenter(first));
        await tester.pump(const Duration(milliseconds: 700));
        await g.moveBy(const Offset(0, 140));
        await tester.pump(const Duration(milliseconds: 100));
        await g.moveBy(const Offset(0, 80));
        await tester.pump(const Duration(milliseconds: 100));
        await g.up();
        await settle(tester);
        final order =
            cont(tester).read(settingsLayoutProvider).order['app'] ?? const [];
        expect(order, isNotEmpty);
        expect(order.first, isNot('appearance'));
        await teardown(tester);
      });
    });
    group('Lượt 5: ô tổng hợp Kho, kéo hiện thanh', () {
      testWidgets('Kho: nhấn giữ ô tổng hợp vào chế độ sắp xếp; chạm Tổng chi phí = lọc tất cả',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 2, 'ui.view.stock.tiles': true});
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        await drive(tester, c.read(demoSeederProvider).run());
        await settle(tester);
        expect(find.text('Tổng chi phí'), findsOneWidget);
        await tester.tap(find.text('Tổng chi phí'));
        await settle(tester);
        await tester.longPress(find.text('Tổng chi phí'));
        await settle(tester);
        expect(find.text('Xong'), findsWidgets);
        await teardown(tester);
      });

      testWidgets('kéo tay quá cuối trang: thanh hiện lại theo ngón tay',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 1});
        final c = ProviderScope.containerOf(tester.element(find.byType(FarmDiaryApp)));
        await drive(tester, c.read(demoSeederProvider).run());
        await settle(tester);
        final list = find
            .descendant(of: find.byType(DiaryPage), matching: find.byType(Scrollable))
            .first;
        final visible = c.read(barsVisibleProvider);
        await tester.drag(list, const Offset(0, -500));
        await settle(tester);
        expect(visible.value, isFalse);
        // Kéo tiếp tới cuối trang rồi kéo thêm quá đà: không hiện gì (không giật).
        await tester.drag(list, const Offset(0, -4000));
        await settle(tester);
        expect(visible.value, isFalse);
        // Nút lên đầu trang hiện ở cuối trang; bấm thì về đầu.
        final btn = find.byKey(const ValueKey('scroll-top'));
        expect(btn, findsOneWidget);
        await tester.tap(btn);
        await settle(tester);
        expect(visible.value, isTrue);
        await teardown(tester);
      });
    });
    group('Nút + (Lượt 3c)', () {
      testWidgets('Hôm nay: chạm nút + mở menu lớn; Nhật ký: mở thẳng thêm ca',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester);
        await tester.tap(find.byType(QuickAddButton));
        await settle(tester);
        // Menu lớn: đủ các mục, chưa mở form.
        for (final l in ['Công thức', 'Chi phí', 'Trả công', 'Vật tư', 'Phân thuốc', 'Thêm ca']) {
          expect(find.text(l), findsWidgets);
        }
        expect(find.text('Thêm ca làm'), findsNothing);
        await tester.tap(find.text('Thêm ca').last);
        await settle(tester);
        expect(find.text('Thêm ca làm'), findsOneWidget);
        await teardown(tester);
      });

      testWidgets('mặc định theo trang: Nhật ký, Kho (Phân thuốc / Vật tư / Thư viện), Thống kê › Tiền',
          (tester) async {
        expect(QuickAddAction.defaultFor(AppTab.today), isNull);
        expect(QuickAddAction.defaultFor(AppTab.diary), QuickAddAction.addShift);
        expect(QuickAddAction.defaultFor(AppTab.inventory, sub: 0), QuickAddAction.pesticide);
        expect(QuickAddAction.defaultFor(AppTab.inventory, sub: 1), QuickAddAction.supply);
        expect(QuickAddAction.defaultFor(AppTab.inventory, sub: InventorySub.library), isNull);
        expect(QuickAddAction.defaultFor(AppTab.stats, sub: StatsSub.money), QuickAddAction.payWage);
        expect(QuickAddAction.defaultFor(AppTab.stats, sub: StatsSub.money, moneySub: 1),
            QuickAddAction.expense);
        expect(QuickAddAction.defaultFor(AppTab.stats, sub: StatsSub.work), isNull);
      });

      testWidgets('Kho (điện thoại): + Phân thuốc, gõ tên trùng → Mở chi tiết mặt hàng cũ',
          (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 2});
        await seed(tester);
        await tester.tap(find.byType(QuickAddButton));
        await settle(tester);
        await tester.enterText(find.widgetWithText(TextField, 'Tên *'), 'Aliete');
        await settle(tester);
        expect(find.text('Có thể trùng với mặt hàng đã có'), findsOneWidget);
        // Bàn phím đang mở: thanh dưới (chứa nút +) bị gỡ khỏi cây.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await settle(tester);
        await tester.tap(find.widgetWithText(TextButton, 'Mở'));
        await settle(tester);
        expect(find.text('Thêm mặt hàng'), findsNothing);
        expect(find.text('32 gói'), findsWidgets);
        await teardown(tester);
      });

      testWidgets('Tiền › Chi phí: chạm nút + mở thẳng form chi phí', (tester) async {
        await sized(tester, const Size(412, 915));
        await pumpApp(tester, initialPrefs: {'ui.view.tab': 3, 'ui.view.stats': 0, 'ui.view.money': 1});
        await tester.tap(find.byType(QuickAddButton));
        await settle(tester);
        expect(find.text('Thêm chi phí'), findsWidgets);
        await teardown(tester);
      });
    });
  });
}

/// Bơm khung hình để các Future của Drift (vùng giả) chạy xong.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Chờ một Future tạo trong vùng giả bằng cách pump tới khi xong.
Future<T> drive<T>(WidgetTester tester, Future<T> future) async {
  var done = false;
  T? value;
  Object? error;
  StackTrace? stack;
  future.then(
    (v) {
      value = v;
      done = true;
    },
    onError: (Object e, StackTrace s) {
      error = e;
      stack = s;
      done = true;
    },
  );
  for (var i = 0; i < 2000 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 5));
  }
  if (!done) fail('Future không hoàn tất sau 2000 lần pump');
  if (error != null) Error.throwWithStackTrace(error!, stack!);
  return value as T;
}

class _FakeSync implements SyncTransport {
  _FakeSync(this.calls);
  final List<String> calls;

  @override
  Future<Map<String, Object?>> call(String action,
      [Map<String, Object?> body = const {}]) async {
    calls.add(action);
    return {'ok': true, 'stale': <Object>[], 'records': <Object>[], 'cursor': 1};
  }
}

class _FakePort implements NotificationPort {
  final shown = <String>[];
  @override
  Future<bool> init() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> scheduleReminder(DateTime at, String title, String body,
      {String? link}) async {}
  @override
  Future<void> cancelReminder() async {}
  final once = <int, DateTime>{};
  final links = <int, String>{};
  @override
  Future<void> scheduleOnce(int id, DateTime at, String title, String body,
      {String? link}) async {
    once[id] = at;
    if (link != null) links[id] = link;
  }
  @override
  Future<void> cancelOnce(int id) async {
    once.remove(id);
  }
  @override
  Future<void> showNow(String title, String body, {String? link}) async =>
      shown.add(body);

  final tapped = StreamController<String>.broadcast();
  String? launchedBy;
  @override
  Stream<String> get taps => tapped.stream;
  @override
  Future<String?> launchLink() async => launchedBy;
}


























class _FakeRelease extends GitHubReleaseChecker {
  @override
  Future<AppUpdateInfo?> check(int currentBuild) async => const AppUpdateInfo(
        version: '2.36.0',
        build: 86,
        apk: 'https://x/a.apk',
        sizeBytes: 85486289,
        notes: '- Màn hình khởi động mới, 1 giây.\n'
            '- Tổng quan: ở trang cuối lướt tiếp thì sang Nhật ký.\n'
            '- Lịch sử: số lần theo tháng thẳng hàng đều nhau.',
      );
}
