import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../data/system/home_widget_sync.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/detail_state.dart';
import '../../state/navigation/nav_controller.dart';
import '../../state/navigation/sub_tab_request.dart';
import '../../core/i18n/i18n.dart';
import '../../state/settings/app_settings.dart';
import '../../state/weather_state.dart';
import '../details/master_detail.dart';
import 'quick_add.dart';

/// Lệnh mở app từ widget màn hình chính (`farmdiary://widget/...`).
sealed class WidgetLink {
  const WidgetLink();

  static WidgetLink? parse(Uri? uri) {
    if (uri == null || uri.scheme != 'farmdiary') return null;
    final seg = uri.pathSegments;
    switch (seg.isEmpty ? '' : seg.first) {
      case 'add':
        final a = switch (seg.length > 1 ? seg[1] : '') {
          'shift' => QuickAddAction.addShift,
          'drug' => QuickAddAction.pesticide,
          'supply' => QuickAddAction.supply,
          _ => null,
        };
        return a == null ? null : WidgetAdd(a);
      case 'stats':
        return const WidgetTab(AppTab.stats);
      case 'today':
        return const WidgetTab(AppTab.today);
      case 'shift':
        final id = uri.queryParameters['id'] ?? '';
        return id.isEmpty ? const WidgetTab(AppTab.today) : WidgetShift(id);
    }
    return null;
  }
}

class WidgetAdd extends WidgetLink {
  const WidgetAdd(this.action);
  final QuickAddAction action;
}

class WidgetTab extends WidgetLink {
  const WidgetTab(this.tab);
  final AppTab tab;
}

class WidgetShift extends WidgetLink {
  const WidgetShift(this.id);
  final String id;
}

/// Bật widget màn hình chính (chỉ Android; test tắt để không gọi kênh gốc).
final homeWidgetEnabledProvider =
    Provider<bool>((ref) => HomeWidgetSync.supported);

/// Bọc khung app: đẩy số liệu ra widget khi dữ liệu đổi (gom 2 giây) và xử lý
/// lệnh bấm từ widget (lúc mở app và khi app đang chạy).
class HomeWidgetHost extends ConsumerStatefulWidget {
  const HomeWidgetHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<HomeWidgetHost> createState() => _HomeWidgetHostState();
}

class _HomeWidgetHostState extends ConsumerState<HomeWidgetHost>
    with WidgetsBindingObserver {
  Timer? _debounce;
  StreamSubscription<Uri?>? _clicks;

  @override
  void initState() {
    super.initState();
    if (!ref.read(homeWidgetEnabledProvider)) return;
    WidgetsBinding.instance.addObserver(this);
    void on(Object? a, Object? b) => _schedule();
    ref.listenManual(shiftsProvider, on);
    ref.listenManual(laborProvider, on);
    ref.listenManual(paymentsProvider, on);
    ref.listenManual(expensesProvider, on);
    ref.listenManual(costFactsProvider, on);
    ref.listenManual(purchaseFactsProvider, on);
    ref.listenManual(
        weatherControllerProvider.select((w) => w.snapshot?.fetchedAt),
        (a, b) => _schedule());
    ref.listenManual(effectiveLanguageProvider, on);
    // Đổi Kính / Phẳng hay độ trong suốt → widget đổi theo.
    ref.listenManual(
        appSettingsProvider.select((s) => (s.glass, s.glassClear)), on);
    _schedule();
    _clicks = HomeWidget.widgetClicked.listen(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _open(await HomeWidget.initiallyLaunchedFromHomeWidget());
      } on Object catch (e) {
        debugPrint('Widget: $e');
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _clicks?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ra màn hình chính: cập nhật ngay (sang ngày mới, giờ cập nhật).
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      _schedule(const Duration(milliseconds: 300));
    }
  }

  void _schedule([Duration wait = const Duration(seconds: 2)]) {
    _debounce?.cancel();
    _debounce = Timer(wait, () {
      if (!mounted) return;
      HomeWidgetSync.refresh(ref.read(appDatabaseProvider),
          prefs: ref.read(sharedPreferencesProvider));
    });
  }

  Future<void> _open(Uri? uri) async {
    final link = WidgetLink.parse(uri);
    if (link == null || !mounted) return;
    // Đóng bảng / form đang mở để lệnh mới hiện ngay trên khung app.
    Navigator.of(context, rootNavigator: true)
        .popUntil((r) => r.isFirst);
    final nav = ref.read(navControllerProvider);
    switch (link) {
      case WidgetAdd(:final action):
        await performQuickAdd(context, ref, action);
      case WidgetTab(:final tab):
        // Widget Thống kê tháng → Thống kê › Tổng chi.
        tab == AppTab.stats
            ? goToSubTab(ref.read, AppTab.stats, StatsSub.cost)
            : nav.goTo(tab);
      case WidgetShift(:final id):
        nav.goTo(AppTab.diary);
        final detail = DetailRef.shift(id);
        if (Breakpoints.isSplit(MediaQuery.sizeOf(context))) {
          ref.read(openDetailsProvider.notifier).open(AppTab.diary, detail);
        } else {
          await openDetail(context, ref, detail);
        }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
