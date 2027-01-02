import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import 'core/i18n/i18n.dart';
import 'core/theme/app_theme.dart';
import 'state/settings/app_settings.dart';
import 'ui/onboarding/onboarding_page.dart';
import 'ui/shell/app_shell.dart';
import 'ui/shell/route_depth.dart';
import 'ui/shell/splash.dart';
import 'ui/widgets/keyboard_guard.dart';
import 'ui/widgets/keyboard_scope.dart';
import 'ui/shell/day_reminder.dart';
import 'ui/shell/donate.dart';
import 'ui/shell/home_widget_host.dart';
import 'ui/shell/update_dialog.dart';
import 'ui/shell/web_theme_color.dart';
import 'ui/widgets/app_backdrop.dart';

class FarmDiaryApp extends ConsumerWidget {
  const FarmDiaryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Chỉ rebuild MaterialApp khi đổi giao diện/màu, không khi đổi cài đặt khác.
    final mode = ref.watch(appSettingsProvider.select((s) => s.themeMode));
    final light = ref
        .watch(appSettingsProvider.select((s) => s.rolesFor(Brightness.light)));
    final dark = ref
        .watch(appSettingsProvider.select((s) => s.rolesFor(Brightness.dark)));
    final glass = ref.watch(appSettingsProvider.select((s) => s.glassStyle));
    final lang = ref.watch(effectiveLanguageProvider);
    // Đặt trước khi dựng: mọi .tr bên dưới đọc ngôn ngữ này.
    I18n.lang = lang;
    Intl.defaultLocale = lang.code;

    return MaterialApp(
      title: 'Nhật ký nông nghiệp'.tr,
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: AppTheme.light(light, glass: glass),
      darkTheme: AppTheme.dark(dark, glass: glass),
      themeAnimationDuration: const Duration(milliseconds: 220),
      locale:
          lang == AppLang.vi ? const Locale('vi', 'VN') : const Locale('en'),
      supportedLocales: const [Locale('vi', 'VN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      navigatorObservers: [RouteDepthObserver()],
      builder: (context, child) {
        // Toàn màn hình: thanh hệ thống trong suốt, bỏ lớp phủ mờ của Android
        // dưới thanh điều hướng (contrast enforcement).
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            // Web: màu này thành meta theme-color của trình duyệt — trong suốt
            // bị vẽ thành dải đen → dùng màu nền app (theo Sáng / Tối).
            statusBarColor:
                kIsWeb ? AppTheme.page(Theme.of(context)) : Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
          ),
          child: WebThemeColor(
            title: 'Nhật ký nông nghiệp'.tr,
            child: DateFormatRefresh(
              child: KeyboardGuard(
                child: KeyboardScope(
                    child: SplashHost(
                        child: AppBackdrop(
                            child: child ?? const SizedBox.shrink()))),
              ),
            ),
          ),
        );
      },
      home: const OnboardingHost(
          child: UpdateHost(
              child: DayReminderHost(
                  child:
                      HomeWidgetHost(child: DonateHost(child: AppShell()))))),
    );
  }
}
