import 'package:material_ui/material_ui.dart';
import '../../core/theme/glass_style.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/breakpoints.dart';
import '../../state/settings/app_settings.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/detail_state.dart';
import '../widgets/function_strip.dart';
import 'detail_view.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';
import '../widgets/glass.dart';

/// Cho các ô trong danh sách biết mình thuộc tab nào và trang đang chia
/// Master–Detail hay không.
class MasterDetailScope extends InheritedWidget {
  const MasterDetailScope({
    super.key,
    required this.tab,
    required this.split,
    this.masterWidth,
    this.fullWidth,
    required super.child,
  });

  final AppTab tab;
  final bool split;

  /// Bề ngang danh sách khi khung phải đã mở/đóng xong (ổn định suốt hiệu ứng),
  /// để lưới ô giữ nguyên số cột lúc co giãn.
  final double? masterWidth;

  /// Bề ngang khi chưa mở khung phải (không đổi lúc mở/đóng).
  final double? fullWidth;

  static MasterDetailScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MasterDetailScope>();

  @override
  bool updateShouldNotify(MasterDetailScope old) =>
      old.tab != tab || old.split != split || old.masterWidth != masterWidth ||
      old.fullWidth != fullWidth;
}

/// Khung Master–Detail của một tab.
///
/// - Vùng trang >= 1000 px: danh sách bên trái, khung chi tiết bên phải.
///   Mặc định ([reservePane] = false) chỉ mở khung khi chạm một mục (như Hôm
///   nay). Luôn giữ chỗ khi [reservePane] = true (Nhật ký) hoặc khi người
///   dùng bật "Luôn mở cửa sổ bên phải" trong Cài đặt.
/// - Hẹp hơn: chỉ danh sách; bấm mục → bảng trượt lên (cùng nội dung).
class MasterDetail extends ConsumerWidget {
  /// Lề phải của danh sách là 16 nhưng khoảng cách giữa các ô là 12: cho danh sách
  /// tràn thêm 4 px sang khung phải để khoảng cách ô ↔ cửa sổ bằng khoảng cách ô ↔ ô.
  static const double _bleedPx = 4;

  Widget _bleed(Widget child) => LayoutBuilder(
        builder: (context, c) => OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: c.maxWidth + _bleedPx,
          maxWidth: c.maxWidth + _bleedPx,
          child: child,
        ),
      );

  const MasterDetail({
    super.key,
    required this.tab,
    required this.master,
    this.reservePane = false,
    this.forceShow = false,
    this.snapMaster = false,
    this.topPane,
    this.topPaneHeight = 220,
    this.emptyText,
    this.emptyIcon = Icons.touch_app_outlined,
  });

  final AppTab tab;
  final Widget master;
  final bool reservePane;

  /// Mở khung phải dù chưa có mục chi tiết (vd. Nhật ký › Tháng khi đã chọn ngày).
  final bool forceShow;

  /// Danh sách nặng (lưới ô / ảnh): không co giãn theo từng khung hình khi
  /// khung phải mở ra, tránh giật.
  final bool snapMaster;

  /// Ô riêng phía trên khung chi tiết (vd. ca làm trong ngày ở Nhật ký › Tháng).
  final Widget? topPane;

  /// Chiều cao mong muốn của [topPane] (tự thu lại nếu quá nửa khung).
  final double topPaneHeight;
  final String? emptyText;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final split = Breakpoints.isSplit(size);
    if (!split) return MasterDetailScope(tab: tab, split: split, child: master);

    final open = ref.watch(openDetailsProvider.select((m) => m[tab]));
    final paneWidth = Breakpoints.detailWidth(Breakpoints.contentWidth(size),
        compact: Breakpoints.isDual(size));
    final always = ref.watch(appSettingsProvider.select((s) => s.alwaysOpenPane));
    final showPane = reservePane || always || forceShow || open != null;

    return _StripHost(child: LayoutBuilder(builder: (context, rowBox) {
      final settled = showPane ? rowBox.maxWidth - paneWidth : rowBox.maxWidth;
      final scoped = MasterDetailScope(
          tab: tab,
          split: split,
          masterWidth: settled,
          fullWidth: rowBox.maxWidth,
          // Chạm khoảng trống (không trúng ô nào) → đóng khung bên phải.
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: open == null
                ? null
                : () => ref.read(openDetailsProvider.notifier).close(tab),
            child: master,
          ));
      return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: !snapMaster
              ? (showPane ? _bleed(scoped) : scoped)
              // Bố cục nặng (lưới ô, ảnh): dựng ngay ở bề rộng đích, khung phải
              // chỉ cắt dần theo hiệu ứng → không dựng lại mỗi khung hình.
              : Builder(builder: (context) {
                  // Tổng bề ngang = phần còn lại + bề rộng khung đang chạy.
                  final total = rowBox.maxWidth;
                  final target = showPane ? total - paneWidth + _bleedPx : total;
                  return ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: target,
                      maxWidth: target,
                      child: scoped,
                    ),
                  );
                }),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: showPane ? paneWidth : 0,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              minWidth: paneWidth,
              maxWidth: paneWidth,
              child: topPane == null
                  ? _DetailPane(
                      tab: tab,
                      open: open,
                      emptyText: emptyText ?? 'Chọn một mục ở danh sách để xem chi tiết.'.tr,
                      emptyIcon: emptyIcon,
                    )
                  : LayoutBuilder(builder: (context, box) {
                      // Danh sách phía trên luôn hiện; đang xem chi tiết thì thu bớt.
                      final topH = topPaneHeight.clamp(0.0, box.maxHeight * (open != null ? 0.38 : 0.55));
                      return Column(children: [
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: topH <= 0 ? const SizedBox(width: double.infinity) : SizedBox(
                        height: topH,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 10, 16, 0),
                          child: ClippedCard(
                            margin: EdgeInsets.zero,
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerLow,
                            child: MasterDetailScope(
                                tab: tab, split: true, child: topPane!),
                          ),
                        ),
                      )),
                      Expanded(
                        child: _DetailPane(
                          tab: tab,
                          open: open,
                          emptyText: emptyText ?? 'Chọn một mục ở danh sách để xem chi tiết.'.tr,
                          emptyIcon: emptyIcon,
                        ),
                      ),
                    ]);
                    }),
            ),
          ),
        ),
      ],
      );
    }));
  }
}

/// Giữ cột icon của thanh chức năng ở mép ngoài cùng (cạnh thanh điều hướng),
/// ngoài cả khung chi tiết bên phải.
class _StripHost extends StatefulWidget {
  const _StripHost({required this.child});

  final Widget child;

  @override
  State<_StripHost> createState() => _StripHostState();
}

class _StripHostState extends State<_StripHost> {
  final _slot = StripValue();

  @override
  void dispose() {
    _slot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StripSlot(
      notifier: _slot,
      child: ValueListenableBuilder<StripPlacement?>(
        valueListenable: _slot,
        child: widget.child,
        builder: (context, v, child) => Row(
          children: [
            if (v != null && v.onLeft) v.strip else const SizedBox.shrink(),
            Expanded(child: child!),
            if (v != null && !v.onLeft) v.strip else const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}

/// Khung phải đang thuộc trang nào (chi tiết ẩn nút nổi khi sang trang khác).
class DetailPaneTab extends InheritedWidget {
  const DetailPaneTab({super.key, required this.tab, required super.child});

  final AppTab tab;

  static AppTab? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DetailPaneTab>()?.tab;

  @override
  bool updateShouldNotify(DetailPaneTab old) => old.tab != tab;
}

class _DetailPane extends ConsumerWidget {
  const _DetailPane({
    required this.tab,
    required this.open,
    required this.emptyText,
    required this.emptyIcon,
  });

  final AppTab tab;
  final DetailRef? open;
  final String? emptyText;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    void close() => ref.read(openDetailsProvider.notifier).close(tab);

    return Padding(
      padding: EdgeInsets.fromLTRB(
          0, 10, 16, 18 + MediaQuery.viewPaddingOf(context).bottom),
      child: ClippedCard(
        margin: EdgeInsets.zero,
        color: GlassStyle.of(context).on ? null : scheme.surfaceContainerLow,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          transitionBuilder: _slideUp,
          child: open == null
              ? _EmptyPane(text: emptyText ?? 'Chọn một mục ở danh sách để xem chi tiết.'.tr, icon: emptyIcon)
              : Builder(builder: (context) {
                  final d = open!;
                  // Ca làm đã có nút đóng riêng; ảnh đóng bằng chạm khoảng trống.
                  final ownClose = d.kind == DetailKind.shift ||
                      d.kind == DetailKind.photo;
                  final scroll = SingleChildScrollView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(20, ownClose ? 14 : 0, 20, 20),
                    child: DetailPaneTab(
                      tab: tab,
                      child: DetailView(
                      detail: d,
                      onClose: close,
                      // Mở mục khác (vd gộp xong → mặt hàng đích) ở cùng khung.
                      onOpen: (x) =>
                          ref.read(openDetailsProvider.notifier).open(tab, x),
                      ),
                    ),
                  );
                  return Column(
                    key: ValueKey(open),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!ownClose)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 6, 6, 0),
                            child: IconButton(
                              tooltip: 'Đóng (Esc)'.tr,
                              onPressed: close,
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ),
                        ),
                      Expanded(
                        child: d.kind == DetailKind.photo
                            ? Stack(children: [
                                // Chạm khoảng trống quanh nội dung thì đóng.
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: close,
                                  ),
                                ),
                                scroll,
                              ])
                            : scroll,
                      ),
                    ],
                  );
                }),
        ),
      ),
    );
  }
}

class _EmptyPane extends StatelessWidget {
  const _EmptyPane({required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mở chi tiết: khung bên phải nếu trang đang chia, ngược lại bảng trượt lên.
Future<void> openDetail(
  BuildContext context,
  WidgetRef ref,
  DetailRef detail,
) async {
  final scope = MasterDetailScope.maybeOf(context);
  if (scope != null && scope.split) {
    ref.read(openDetailsProvider.notifier).open(scope.tab, detail);
    return;
  }
  await showAppSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    // Bàn phím mở: bảng co lại phía trên bàn phím để ô đang nhập luôn thấy.
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: (MediaQuery.sizeOf(ctx).height -
                  MediaQuery.viewInsetsOf(ctx).bottom) *
              0.85,
        ),
        child: _SheetDetail(initial: detail),
      ),
    ),
  );
}

/// Nội dung bảng trượt lên: có thể chuyển sang mục khác ngay trong bảng.
class _SheetDetail extends StatefulWidget {
  const _SheetDetail({required this.initial});

  final DetailRef initial;

  @override
  State<_SheetDetail> createState() => _SheetDetailState();
}

class _SheetDetailState extends State<_SheetDetail> {
  late DetailRef _current = widget.initial;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        transitionBuilder: _slideUp,
        child: DetailView(
          key: ValueKey(_current),
          detail: _current,
          inSheet: true,
          onClose: () => Navigator.of(context).pop(),
          onOpen: (d) => setState(() => _current = d),
        ),
      ),
    );
  }
}

/// Ô trong danh sách có đang được mở ở khung chi tiết không (để tô viền).
bool isDetailSelected(BuildContext context, WidgetRef ref, DetailRef detail) {
  final scope = MasterDetailScope.maybeOf(context);
  if (scope == null || !scope.split) return false;
  return ref.watch(openDetailsProvider.select((m) => m[scope.tab])) == detail;
}

/// Viền nổi bật cho ô đang mở.
ShapeBorder? selectedCardShape(BuildContext context, bool selected) =>
    selected ? outlinedCardShape(context) : null;

/// Viền mảnh màu nhấn, bo góc đúng bằng thẻ của giao diện đang dùng (không bị
/// khung cắt bo góc phía ngoài xén mất bốn góc).
ShapeBorder outlinedCardShape(BuildContext context) {
  final theme = Theme.of(context);
  final shape = theme.cardTheme.shape;
  return RoundedRectangleBorder(
    borderRadius: shape is RoundedRectangleBorder
        ? shape.borderRadius
        : BorderRadius.circular(16),
    side: BorderSide(
        color: theme.colorScheme.primary.withValues(alpha: 0.85), width: 1.2),
  );
}

/// Nội dung khung chi tiết trượt lên + hiện dần (không xuất hiện chớp nhoáng).
Widget _slideUp(Widget child, Animation<double> animation) {
  final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position:
          Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(curved),
      child: child,
    ),
  );
}
