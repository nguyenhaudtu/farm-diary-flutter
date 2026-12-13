import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../state/settings/app_settings.dart';
import '../forms/shift_actions.dart';
import '../pages/misc/guide_page.dart';
import '../pages/misc/history_page.dart';
import '../pages/misc/memory_page.dart';
import '../pages/misc/recipes_page.dart';
import '../pages/misc/remind_page.dart';
import '../pages/settings/settings_page.dart';
import '../../core/i18n/i18n.dart';

/// Công cụ trên Header (điện thoại) / cột trái (màn rộng).
/// Hoàn tác / Làm lại nằm trong trang Lịch sử.
enum ShellTool {
  remind('Nhắc lại', Icons.notifications_none_rounded),
  history('Lịch sử', Icons.history_rounded),
  memories('Kỷ niệm', Icons.psychology_outlined),
  recipes('Công thức', Icons.science_outlined),
  guide('Cẩm nang', Icons.menu_book_outlined),
  settings('Cài đặt', Icons.settings_outlined);

  const ShellTool(this._label, this.icon);
  final String _label;
  String get label => _label.tr;
  final IconData icon;
}

/// Thứ tự nút theo cài đặt (giữ lâu để đổi); tên lạ bỏ, nút thiếu thêm cuối.
List<ShellTool> orderTools(List<String> saved) {
  final out = <ShellTool>[];
  for (final n in saved) {
    final t = ShellTool.values.where((e) => e.name == n).firstOrNull;
    if (t != null && !out.contains(t)) out.add(t);
  }
  for (final t in ShellTool.values) {
    if (!out.contains(t)) out.add(t);
  }
  return out;
}

final orderedToolsProvider = Provider<List<ShellTool>>(
  (ref) => orderTools(ref.watch(appSettingsProvider.select((s) => s.toolOrder))),
);

void runShellTool(BuildContext context, WidgetRef ref, ShellTool tool) {
  // Mọi màn hình: một cửa sổ popup chung, bấm / vuốt thanh chọn để đổi công cụ.
  _openTools(context, ref, tool);
  return;
  // ignore: dead_code
  switch (tool) {
    case ShellTool.remind:
      remindShiftFlow(context, ref);
    case ShellTool.history:
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const HistoryPage()));
    case ShellTool.memories:
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const MemoryPage()));
    case ShellTool.recipes:
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const RecipesPage()));
    case ShellTool.guide:
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const GuidePage()));
    case ShellTool.settings:
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const SettingsPage()));
  }
}

Widget _toolPage(ShellTool t) => switch (t) {
      ShellTool.remind => const RemindPage(),
      ShellTool.history => const HistoryPage(),
      ShellTool.memories => const MemoryPage(),
      ShellTool.recipes => const RecipesPage(),
      ShellTool.guide => const GuidePage(),
      ShellTool.settings => const SettingsPage(),
    };
/// Cho các trang trong popup công cụ biết popup đang ở chế độ gọn (điện thoại
/// xoay ngang): trang tự bỏ thanh dưới, dùng thanh của popup.
class ToolPopupScope extends InheritedWidget {
  const ToolPopupScope({
    super.key,
    required this.compact,
    this.keyboard = false,
    required super.child,
  });

  final bool compact;

  /// Bàn phím đang mở (popup đã tự co phía trên bàn phím).
  final bool keyboard;

  static bool keyboardOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ToolPopupScope>()?.keyboard ??
      false;

  static bool compactOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ToolPopupScope>()?.compact ??
      false;

  @override
  bool updateShouldNotify(ToolPopupScope old) =>
      old.compact != compact || old.keyboard != keyboard;
}

/// Ô tìm kiếm Cài đặt đang mở (popup gọn: nút kính lúp ở thanh dưới popup).
class SettingsSearchOpen extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final settingsSearchOpenProvider =
    NotifierProvider<SettingsSearchOpen, bool>(SettingsSearchOpen.new);

/// Màn rộng: cửa sổ popup lớn trong vùng nội dung, cụm điều hướng vẫn hiện
/// (không bị che / làm tối). Xoay về màn thường thì popup tự đóng.
void _openTools(BuildContext context, WidgetRef ref, ShellTool initial) {
  final tools = ref.read(orderedToolsProvider);
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng'.tr,
    // Tối cả nền phía sau (kể cả cột điều hướng); chạm nền để đóng.
    barrierColor: const Color(0x73000000),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (ctx, a, s, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
    pageBuilder: (ctx, a, s) => _ToolsRoute(tools: tools, initial: initial),
  );
}

/// Khung popup: tính lại theo kích thước hiện tại (xoay máy), tự đóng khi
/// không còn là màn rộng.
class _ToolsRoute extends ConsumerWidget {
  const _ToolsRoute({required this.tools, required this.initial});

  final List<ShellTool> tools;
  final ShellTool initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final wide = Breakpoints.isWide(size);
    final side = ref.watch(appSettingsProvider.select((s) => s.navSide));
    final (railL, railR) = wide
        ? Breakpoints.railInsets(size,
            navLeft: Breakpoints.navOnLeft(size, side == NavSide.left))
        : (0.0, 0.0);
    final dual = Breakpoints.isDual(size);
    // Điện thoại dọc: popup gần kín màn, tránh tai thỏ / thanh hệ thống và co
    // lại phía trên bàn phím.
    final pad = MediaQuery.paddingOf(context);
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final small = !wide;
    final edge = small ? 8.0 : (dual ? 6.0 : 24.0);
    // Bàn phím mở: popup co lại, đáy sát bàn phím (mọi cỡ màn hình).
    final topPad = edge + (small ? pad.top : 0.0);
    final botPad = kb > 0 ? kb + 6 : edge + (small ? pad.bottom : 0.0);
    return Padding(
      padding: EdgeInsets.only(left: railL, right: railR),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: const SizedBox.expand(),
            ),
          ),
          Center(
            child: Padding(
              padding: EdgeInsets.fromLTRB(edge, topPad, edge, botPad),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: 1180,
                    maxHeight: (size.height - topPad - botPad).clamp(120.0, 4000.0)),
                child: Material(
                  elevation: 12,
                  borderRadius: BorderRadius.circular(dual ? 18 : 24),
                  clipBehavior: Clip.antiAlias,
                  color: Theme.of(context).colorScheme.surface,
                  child: _ToolsPopup(
                    tools: tools,
                    initial: initial,
                    bottom: ref.watch(appSettingsProvider.select((s) => s.tabBarPos)) ==
                        TabBarPos.bottom,
                    compact: dual,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
/// Giữ lâu một nút → hộp thoại kéo thả đổi vị trí các nút.
Future<void> showToolOrderDialog(BuildContext context, WidgetRef ref) {
  HapticFeedback.mediumImpact();
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ToolOrderDialog(
      initial: ref.read(orderedToolsProvider),
      onChanged: (l) => ref
          .read(appSettingsProvider.notifier)
          .setToolOrder([for (final t in l) t.name]),
    ),
  );
}

class _ToolOrderDialog extends StatefulWidget {
  const _ToolOrderDialog({required this.initial, required this.onChanged});

  final List<ShellTool> initial;
  final ValueChanged<List<ShellTool>> onChanged;

  @override
  State<_ToolOrderDialog> createState() => _ToolOrderDialogState();
}

class _ToolOrderDialogState extends State<_ToolOrderDialog> {
  late List<ShellTool> _list = [...widget.initial];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Sắp xếp thanh công cụ'.tr),
      content: SizedBox(
        width: 320,
        child: ReorderableListView(
          shrinkWrap: true,
          buildDefaultDragHandles: true,
          onReorderItem: (o, n) {
            setState(() => _list.insert(n, _list.removeAt(o)));
            widget.onChanged(_list);
          },
          children: [
            for (final t in _list)
              ListTile(
                key: ValueKey(t),
                dense: true,
                leading: Icon(t.icon),
                title: Text(t.label),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() => _list = [...ShellTool.values]);
            widget.onChanged(_list);
          },
          child: Text('Mặc định'.tr),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Xong'),
        ),
      ],
    );
  }
}

/// Bọc nút công cụ: nhãn khi rê chuột / giữ lâu = đổi vị trí.
class ToolHold extends ConsumerStatefulWidget {
  const ToolHold({
    super.key,
    required this.message,
    required this.tool,
    required this.child,
    this.axis = Axis.horizontal,
    this.gap = 0,
  });

  final String message;
  final ShellTool tool;
  final Widget child;

  /// Hướng xếp các nút; [gap] = khoảng cách giữa hai nút liền nhau.
  final Axis axis;
  final double gap;

  @override
  ConsumerState<ToolHold> createState() => _ToolHoldState();
}

class _ToolHoldState extends ConsumerState<ToolHold> {
  double _consumed = 0;
  double _extent = 44;

  /// Nút đang được giữ (ô trên thanh giữ nguyên, nút bên trong đổi chỗ).
  late ShellTool _held = widget.tool;

  void _swap(int dir) {
    final order = [...ref.read(orderedToolsProvider)];
    final i = order.indexOf(_held);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= order.length) return;
    order.insert(j, order.removeAt(i));
    HapticFeedback.selectionClick();
    ref
        .read(appSettingsProvider.notifier)
        .setToolOrder([for (final t in order) t.name]);
    _consumed += dir * _extent;
  }

  @override
  Widget build(BuildContext context) {
    final horizontal = widget.axis == Axis.horizontal;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Giữ rồi kéo dọc / ngang thanh: nút đổi chỗ ngay với nút bên cạnh.
      onLongPressStart: (_) {
        HapticFeedback.mediumImpact();
        _held = widget.tool;
        final size = (context.findRenderObject() as RenderBox?)?.size;
        if (size != null) {
          _extent = (horizontal ? size.width : size.height) + widget.gap;
        }
        _consumed = 0;
      },
      onLongPressMoveUpdate: (d) {
        final off = horizontal
            ? d.offsetFromOrigin.dx
            : d.offsetFromOrigin.dy;
        final rel = off - _consumed;
        if (rel > _extent * 0.55) {
          _swap(1);
        } else if (rel < -_extent * 0.55) {
          _swap(-1);
        }
      },
      child: Tooltip(
        message: widget.message,
        triggerMode: TooltipTriggerMode.manual,
        child: widget.child,
      ),
    );
  }
}

/// Hàng icon công cụ cho Header điện thoại.
class HeaderToolbar extends ConsumerWidget {
  const HeaderToolbar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tools = ref.watch(orderedToolsProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final tool in tools)
          ToolHold(
            message: tool.label,
            tool: tool,
            child: IconButton(
              visualDensity: VisualDensity.compact,
              constraints:
                  const BoxConstraints.tightFor(width: 44, height: 40),
              padding: EdgeInsets.zero,
              iconSize: 22,
              onPressed: () => runShellTool(context, ref, tool),
              icon: Icon(tool.icon),
            ),
          ),
      ],
    );
  }
}


/// Nội dung popup công cụ: thanh chọn trên đầu (chạm hoặc giữ vuốt để đổi), bên
/// dưới là trang của công cụ đang chọn.
class _ToolsPopup extends StatefulWidget {
  const _ToolsPopup({
    required this.tools,
    required this.initial,
    required this.bottom,
    required this.compact,
  });

  final List<ShellTool> tools;
  final ShellTool initial;

  /// Màn dọc: thanh chọn công cụ nằm cạnh dưới popup cho dễ bấm.
  final bool bottom;

  /// Điện thoại xoay ngang: chữ nhỏ, khoảng cách gọn.
  final bool compact;

  @override
  State<_ToolsPopup> createState() => _ToolsPopupState();
}

class _ToolsPopupState extends State<_ToolsPopup> {
  late final PageController _pages =
      PageController(initialPage: widget.tools.indexOf(widget.initial));
  late int _index = widget.tools.indexOf(widget.initial);
  late final ValueNotifier<double> _posN = ValueNotifier(_index.toDouble());
  Ticker? _tick;
  bool _dragging = false;

  @override
  void dispose() {
    _tick?.dispose();
    _posN.dispose();
    _pages.dispose();
    super.dispose();
  }

  /// Viên nền trượt êm tới vị trí [to] (số thực theo chỉ số công cụ).
  void _animatePos(double to) {
    _tick?.dispose();
    final from = _posN.value;
    if ((from - to).abs() < 0.001) {
      _posN.value = to;
      return;
    }
    late final Ticker t;
    t = Ticker((e) {
      final f = (e.inMilliseconds / 220).clamp(0.0, 1.0);
      _posN.value = from + (to - from) * Curves.easeOutCubic.transform(f);
      if (f >= 1) t.stop();
    });
    _tick = t;
    t.start();
  }

  /// Đổi trang công cụ (trong lúc vuốt thì viên nền do ngón tay điều khiển).
  void _switchTo(int i) {
    final target = i.clamp(0, widget.tools.length - 1);
    if (target == _index) return;
    setState(() => _index = target);
    _pages.animateToPage(target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic);
  }

  void _go(int i) {
    _switchTo(i);
    if (!_dragging) _animatePos(i.clamp(0, widget.tools.length - 1).toDouble());
  }
  /// Thanh chọn có chữ (màn lớn): chạm hoặc giữ rồi trượt qua lại như thanh
  /// điều hướng — viên nền đi theo ngón tay, nhấc ra thì trượt êm về mục chọn.
  Widget _labelSelector(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tools = widget.tools;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / tools.length;
        final narrow = w < 96; // điện thoại dọc: chỉ icon
        double posAt(double dx) =>
            (dx / w - 0.5).clamp(0.0, tools.length - 1.0).toDouble();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) {
            HapticFeedback.selectionClick();
            _dragging = true;
            _tick?.dispose();
            _tick = null;
            _posN.value = posAt(d.localPosition.dx);
            _switchTo(_posN.value.round());
          },
          onHorizontalDragUpdate: (d) {
            _posN.value = posAt(d.localPosition.dx);
            _switchTo(_posN.value.round());
          },
          onHorizontalDragEnd: (_) {
            _dragging = false;
            _animatePos(_index.toDouble());
          },
          onHorizontalDragCancel: () {
            _dragging = false;
            _animatePos(_index.toDouble());
          },
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Stack(
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: _posN,
                  builder: (context, pos, _) => Positioned(
                    left: pos * w,
                    width: w,
                    top: 0,
                    bottom: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(19),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(
                    children: [
                      for (final (i, t) in tools.indexed)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(22),
                            onTap: () => _go(i),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(t.icon,
                                    size: 20,
                                    color: i == _index
                                        ? scheme.onPrimaryContainer
                                        : scheme.onSurfaceVariant),
                                if (!narrow) const SizedBox(width: 6),
                                if (!narrow) Flexible(
                                  child: Text(t.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: i == _index
                                              ? scheme.onPrimaryContainer
                                              : scheme.onSurfaceVariant)),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
  /// Điện thoại xoay ngang: một hàng icon ở đáy popup — Home, 5 công cụ, và
  /// kính lúp tìm cài đặt (chỉ khi đang ở Cài đặt) nằm gọn bên phải.
  Widget _iconBar(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    Widget btn(IconData icon, String tip, VoidCallback onTap, {bool on = false}) =>
        IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 40, height: 36),
          padding: EdgeInsets.zero,
          iconSize: 20,
          isSelected: on,
          style: on
              ? IconButton.styleFrom(
                  backgroundColor: scheme.primaryContainer,
                  foregroundColor: scheme.onPrimaryContainer)
              : null,
          onPressed: onTap,
          icon: Icon(icon),
        );
    final onSettings = widget.tools[_index] == ShellTool.settings;
    const cell = 40.0;
    final n = widget.tools.length;
    double posAt(double dx) =>
        (dx / cell - 0.5).clamp(0.0, n - 1.0).toDouble();
    // Cụm công cụ: giữ rồi trượt qua lại như thanh điều hướng.
    final toolsStrip = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (d) {
        HapticFeedback.selectionClick();
        _dragging = true;
        _tick?.dispose();
        _tick = null;
        _posN.value = posAt(d.localPosition.dx);
        _switchTo(_posN.value.round());
      },
      onHorizontalDragUpdate: (d) {
        _posN.value = posAt(d.localPosition.dx);
        _switchTo(_posN.value.round());
      },
      onHorizontalDragEnd: (_) {
        _dragging = false;
        _animatePos(_index.toDouble());
      },
      onHorizontalDragCancel: () {
        _dragging = false;
        _animatePos(_index.toDouble());
      },
      child: SizedBox(
        width: cell * n,
        height: 36,
        child: Stack(
          children: [
            ValueListenableBuilder<double>(
              valueListenable: _posN,
              builder: (context, pos, _) => Positioned(
                left: pos * cell,
                width: cell,
                top: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final (i, t) in widget.tools.indexed)
                  SizedBox(
                    width: cell,
                    child: IconButton(
                      tooltip: t.label,
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints.tightFor(width: cell, height: 36),
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      color: i == _index
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                      onPressed: () => _go(i),
                      icon: Icon(t.icon),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          btn(Icons.home_rounded, 'Về màn hình ứng dụng'.tr,
              () => Navigator.of(context).maybePop()),
          const SizedBox(
              height: 20, child: VerticalDivider(width: 12, thickness: 1)),
          toolsStrip,
          const Spacer(),
          if (onSettings)
            btn(Icons.search_rounded, 'Tìm cài đặt'.tr,
                () => ref.read(settingsSearchOpenProvider.notifier).toggle(),
                on: ref.watch(settingsSearchOpenProvider)),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final pages = Expanded(
      child: PageView(
        controller: _pages,
        physics: const NeverScrollableScrollPhysics(),
        onPageChanged: (_) {},
        children: [for (final t in widget.tools) _toolPage(t)],
      ),
    );
    final Widget body;
    if (widget.compact) {
      body = Consumer(
        builder: (context, ref, _) =>
            Column(children: [pages, _iconBar(context, ref)]),
      );
    } else {
      body = Column(
        children: widget.bottom
            ? [pages, _labelSelector(context)]
            : [_labelSelector(context), pages],
      );
    }
    final theme = Theme.of(context);
    return ToolPopupScope(
      compact: widget.compact,
      keyboard: MediaQuery.viewInsetsOf(context).bottom > 0,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
            padding: EdgeInsets.zero,
            viewPadding: EdgeInsets.zero,
            // Màn nhỏ: khung popup đã tự co phía trên bàn phím, trang bên trong
            // không co thêm lần nữa (tránh mất chỗ nhập liệu).
            viewInsets: EdgeInsets.zero,
            textScaler: TextScaler.linear(widget.compact ? 0.85 : 1)),
        child: Theme(
          data: theme.copyWith(
            visualDensity:
                widget.compact ? VisualDensity.compact : theme.visualDensity,
            // Tiêu đề trang sát thanh chọn hơn.
            appBarTheme: theme.appBarTheme.copyWith(
              toolbarHeight: widget.compact ? 38 : 42,
              titleTextStyle: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            listTileTheme: (widget.compact
                    ? const ListTileThemeData(dense: true, minVerticalPadding: 0)
                    : const ListTileThemeData())
                .copyWith(
              titleTextStyle: theme.textTheme.bodyLarge
                  ?.copyWith(fontWeight: FontWeight.w600, fontSize: 15),
              subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
              selectedColor: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          child: Padding(
              padding: EdgeInsets.only(top: widget.compact ? 2 : (widget.bottom ? 8 : 0)),
              child: body),
        ),
      ),
    );
  }
}
