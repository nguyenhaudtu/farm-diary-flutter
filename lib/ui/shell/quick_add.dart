import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/breakpoints.dart';
import '../../core/theme/glass_style.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/detail_state.dart';
import '../../state/navigation/nav_controller.dart';
import '../../state/navigation/sub_tab_request.dart';
import '../pages/money/money_page.dart' show moneyTabProvider;
import '../../state/settings/view_memory.dart';
import '../../domain/models/stock_item.dart';
import '../details/master_detail.dart';
import '../forms/item_form.dart';
import '../forms/export_dialog.dart';
import '../forms/money_forms.dart';
import '../forms/recipe_actions.dart';
import '../forms/shift_actions.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';
import '../widgets/glass.dart';

/// Các mục trong menu nút + (thứ tự giữ như bản PWA).
enum QuickAddAction {
  recipe('Công thức', Icons.science_outlined),
  expense('Chi phí', Icons.receipt_long_outlined),
  payWage('Trả công', Icons.price_check_rounded),
  supply('Vật tư', Icons.handyman_outlined),
  pesticide('Phân thuốc', Icons.water_drop_outlined),
  cloneShift('Nhân bản ca', Icons.copy_all_rounded),

  /// Thêm ca từ một ca mẫu đã lưu (Chi tiết ca › Lưu mẫu).
  template('Mẫu', Icons.bookmark_added_outlined),
  addShift('Thêm ca', Icons.add_task_rounded),

  /// Chỉ hiện trong menu giữ nút + ở Thống kê › Tổng chi.
  exportData('Xuất dữ liệu', Icons.file_download_outlined);

  const QuickAddAction(this._label, this.icon);
  final String _label;
  String get label => _label.tr;
  final IconData icon;

  /// Chạm nút + → mở thẳng trang thêm khi trang đang xem có đúng một việc thêm:
  /// Nhật ký (ca), Kho › Phân thuốc / Vật tư, Thống kê › Tiền › Công (trả
  /// công) / Chi phí. Còn lại → null = mở menu lớn.
  /// [sub] = tab con đang xem ([InventorySub] / [StatsSub]); [moneySub] =
  /// Công (0) / Chi phí (1) trong Tiền.
  static QuickAddAction? defaultFor(AppTab tab, {int sub = 0, int moneySub = 0}) =>
      switch (tab) {
        AppTab.diary => addShift,
        AppTab.inventory => switch (sub) {
            InventorySub.pesticide => pesticide,
            InventorySub.supply => supply,
            _ => null,
          },
        AppTab.stats =>
          sub == StatsSub.money ? (moneySub == 1 ? expense : payWage) : null,
        AppTab.today => null,
      };
}

Future<void> performQuickAdd(
    BuildContext context, WidgetRef ref, QuickAddAction a) async {
  // Nút + nằm trong thanh dưới, bị gỡ khỏi cây khi bàn phím mở (ví dụ lúc gõ tên
  // trong form) nên context của nút có thể đã chết sau khi form đóng. Dùng
  // ngữ cảnh lớp phủ của Navigator gốc (luôn còn, nằm dưới Navigator) cho mọi việc sau form.
  final nav = Navigator.of(context, rootNavigator: true);
  // ref của nút + cũng chết cùng nút: đọc provider qua container.
  final container = ProviderScope.containerOf(context);
  BuildContext live() => nav.overlay?.context ?? nav.context;
  if (a == QuickAddAction.exportData) {
    await showExportDialog(context);
    return;
  }
  if (a == QuickAddAction.pesticide || a == QuickAddAction.supply) {
    final r = await showItemForm(
      context,
      kind: a == QuickAddAction.pesticide ? StockKind.pesticide : StockKind.supply,
    );
    if (r == null || !live().mounted) return;
    // Lưu xong / chọn mặt hàng có sẵn → sang Kho và mở chi tiết.
    final detail = DetailRef.stockItem(r.itemId);
    container.read(navControllerProvider).goTo(AppTab.inventory);
    if (Breakpoints.isSplit(MediaQuery.sizeOf(live()))) {
      container.read(openDetailsProvider.notifier).open(AppTab.inventory, detail);
    } else {
      await openDetail(live(), ref, detail);
    }
    return;
  }
  if (a == QuickAddAction.recipe) {
    await addRecipe(context, ref);
    return;
  }
  if (a == QuickAddAction.addShift ||
      a == QuickAddAction.cloneShift ||
      a == QuickAddAction.template) {
    final String? id;
    if (a == QuickAddAction.addShift) {
      id = await addShift(context, ref);
    } else {
      id = await cloneShiftFlow(context, ref,
          templates: a == QuickAddAction.template);
    }
    if (id == null || !live().mounted) return;
    // Thêm xong → sang Nhật ký và mở chi tiết ca mới.
    container.read(navControllerProvider).goTo(AppTab.diary);
    final detail = DetailRef.shift(id);
    if (Breakpoints.isSplit(MediaQuery.sizeOf(live()))) {
      container.read(openDetailsProvider.notifier).open(AppTab.diary, detail);
    }
    return;
  }
  if (a == QuickAddAction.expense || a == QuickAddAction.payWage) {
    final ok = a == QuickAddAction.expense
        ? await showExpenseForm(context, ref)
        : await showPayForm(context, ref);
    if (!ok || !live().mounted) return;
    // Lưu xong → sang Thống kê › Tiền, đúng Công / Chi phí.
    container
        .read(moneyTabProvider.notifier)
        .set(a == QuickAddAction.expense ? 1 : 0);
    goToSubTab(container.read, AppTab.stats, StatsSub.money);
    return;
  }
}

Future<void> showQuickAddMenu(
  BuildContext context,
  WidgetRef ref, {
  required bool asPopup,
  bool includeExport = false,
}) async {
  HapticFeedback.mediumImpact();
  final actions = [
    for (final a in QuickAddAction.values)
      if (a != QuickAddAction.exportData || includeExport) a,
  ];
  final QuickAddAction? picked;
  if (asPopup) {
    // Màn rộng: các mục xổ dọc phía trên nút, hiện lên lần lượt từng nút.
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final onRight = topLeft.dx + box.size.width / 2 > overlay.size.width / 2;
    final anchor = onRight
        ? overlay.size.width - topLeft.dx - box.size.width
        : topLeft.dx;
    picked = await showGeneralDialog<QuickAddAction>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Đóng menu'.tr,
      barrierColor: const Color(0x99000000),
      transitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (ctx, a, s) => _QuickAddFan(
        actions: actions,
        animation: a,
        onRight: onRight,
        anchor: anchor,
        bottom: overlay.size.height - topLeft.dy + 10,
      ),
    );  } else {
    picked = await showAppSheet<QuickAddAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => _QuickAddSheet(actions: actions),
    );
  }
  if (picked != null && context.mounted) {
    performQuickAdd(context, ref, picked);
  }
}

/// Menu + màn rộng: cột nút xổ lên từ nút +, mỗi nút trượt lên trễ dần.
class _QuickAddFan extends StatelessWidget {
  const _QuickAddFan({
    required this.actions,
    required this.animation,
    required this.onRight,
    required this.anchor,
    required this.bottom,
  });

  final List<QuickAddAction> actions;
  final Animation<double> animation;
  final bool onRight;
  final double anchor;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = actions.length;
    return Stack(children: [
      Positioned(
        left: onRight ? null : anchor,
        right: onRight ? anchor : null,
        bottom: bottom,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment:
                onRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < n; i++)
                // Nút gần nhất với nút + (cuối danh sách) hiện trước.
                Builder(builder: (context) {
                  final k = n - 1 - i;
                  final start = (k * 0.09).clamp(0.0, 0.7);
                  final t = CurvedAnimation(
                    parent: animation,
                    curve: Interval(start, (start + 0.35).clamp(0.0, 1.0),
                        curve: Curves.easeOutBack),
                  );
                  return AnimatedBuilder(
                    animation: t,
                    builder: (context, child) => Opacity(
                      opacity: t.value.clamp(0.0, 1.0),
                      child: Transform.translate(
                          offset: Offset(0, (1 - t.value) * 36), child: child),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: scheme.surfaceContainerHighest,
                        elevation: 4,
                        shadowColor: Colors.black54,
                        borderRadius: BorderRadius.circular(24),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(actions[i]),
                          child: SizedBox(
                            width: 168,
                            height: 44,
                            child: Row(children: [
                              const SizedBox(width: 18),
                              Icon(actions[i].icon,
                                  size: 20, color: scheme.onSurface),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(actions[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: scheme.onSurface)),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    ]);
  }
}

class _QuickAddSheet extends StatelessWidget {
  const _QuickAddSheet({required this.actions});

  final List<QuickAddAction> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: GridView.count(
        shrinkWrap: true,
        primary: false,
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 8,
        childAspectRatio: 0.9,
        children: [
          for (final a in actions.reversed)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).pop(a),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: Icon(a.icon),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    a.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Nút + tròn (điện thoại) hoặc nút "Thêm" dài (cột trái màn rộng).
/// Chạm = thêm nhanh theo trang; nhấn giữ = menu.
class QuickAddButton extends ConsumerWidget {
  const QuickAddButton({super.key, this.extended = false, this.size = 52});

  final bool extended;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final nav = ref.watch(navControllerProvider);

    void onTap() {
      HapticFeedback.selectionClick();
      final memory = ref.read(viewMemoryProvider);
      final sub = switch (nav.currentTab) {
        AppTab.inventory => memory.index(ViewMemory.stockKind, InventorySub.count),
        AppTab.stats => memory.index(ViewMemory.statsTab, StatsSub.count),
        _ => 0,
      };
      final action = QuickAddAction.defaultFor(nav.currentTab,
          sub: sub, moneySub: ref.read(moneyTabProvider));
      if (action == null) {
        // Trang không có việc thêm mặc định → menu lớn.
        showQuickAddMenu(context, ref, asPopup: context.isWide);
      } else {
        performQuickAdd(context, ref, action);
      }
    }

    // Màn rộng (cả cột gọn): menu bật cạnh nút; điện thoại: bảng trượt lên.
    // Thống kê › Tổng chi: menu giữ có thêm mục Xuất dữ liệu.
    void onLongPress() {
      final memory = ref.read(viewMemoryProvider);
      final export = nav.currentTab == AppTab.stats &&
          memory.index(ViewMemory.statsTab, StatsSub.count) == StatsSub.cost;
      showQuickAddMenu(context, ref, asPopup: context.isWide, includeExport: export);
    }

    final g = GlassStyle.of(context);
    final ink = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      // Chuột phải trên màn rộng cũng mở menu.
      onSecondaryTap: onLongPress,
      child: SizedBox(
        height: extended ? 48 : size,
        width: extended ? double.infinity : size,
        child: extended
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, color: scheme.onPrimary),
                  const SizedBox(width: 8),
                  Text(
                    'Thêm'.tr,
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ],
              )
            : Icon(Icons.add_rounded,
                color: scheme.onPrimary, size: size * 0.5),
      ),
    );

    return Tooltip(
      message: 'Chạm: thêm nhanh · Giữ: mở menu'.tr,
      waitDuration: const Duration(milliseconds: 800),
      child: g.on
          // Kính: mặt kính nhuộm màu nhấn, nửa trên bắt sáng; viền, độ mờ và
          // bóng đổ như thanh điều hướng.
          ? GlassPill(
              color: scheme.primary.withValues(alpha: 1 - g.clear * 0.35),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.12 + 0.2 * g.light),
                      Colors.white.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.6],
                  ),
                ),
                child: ink,
              ),
            )
          : DecoratedBox(
        decoration: extended
            ? const BoxDecoration()
            : BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.35),
                    blurRadius: 20,
                    spreadRadius: 1,
                  ),
                ],
              ),
        child: Material(
        color: scheme.primary,
        shape: extended
            ? const StadiumBorder()
            : const CircleBorder(),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: ink,
      ),
      ),
    );
  }
}

