import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_style.dart';

/// Nền phía sau popup mờ dần theo hiệu ứng mở → popup trong suốt nhìn như kính.
mixin _BlurBarrier<T> on ModalRoute<T> {
  double get sigma;

  @override
  Widget buildModalBarrier() => AnimatedBuilder(
        animation: animation!,
        child: super.buildModalBarrier(),
        builder: (context, child) {
          final s = sigma * animation!.value;
          return BackdropFilter(
            enabled: s >= 0.3,
            filter: ui.ImageFilter.blur(sigmaX: s, sigmaY: s),
            child: child,
          );
        },
      );
}

class _GlassDialogRoute<T> extends DialogRoute<T> with _BlurBarrier<T> {
  _GlassDialogRoute({
    required super.context,
    required super.builder,
    required this.sigma,
    super.themes,
    super.barrierColor,
    super.barrierDismissible,
    super.useSafeArea,
  }) : super(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  @override
  final double sigma;
}

class _GlassSheetRoute<T> extends ModalBottomSheetRoute<T>
    with _BlurBarrier<T> {
  _GlassSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    required this.sigma,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.modalBarrierColor,
    super.constraints,
    super.showDragHandle,
    super.useSafeArea,
  });

  @override
  final double sigma;
}

/// Thay cho `showDialog`: giao diện Kính thì làm mờ nền phía sau.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useSafeArea = true,
}) {
  final g = GlassStyle.of(context);
  if (!g.on || g.sigma < 0.5) {
    return showDialog<T>(
        context: context,
        builder: builder,
        useSafeArea: useSafeArea,
        barrierDismissible: barrierDismissible);
  }
  final nav = Navigator.of(context, rootNavigator: true);
  return nav.push(_GlassDialogRoute<T>(
    context: context,
    builder: builder,
    sigma: g.sigma,
    themes: InheritedTheme.capture(from: context, to: nav.context),
    barrierColor:
        Theme.of(context).dialogTheme.barrierColor ?? Colors.black54,
    barrierDismissible: barrierDismissible,
    useSafeArea: useSafeArea,
  ));
}

/// Thay cho `showModalBottomSheet`: giao diện Kính thì làm mờ nền phía sau.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
  BoxConstraints? constraints,
}) {
  final g = GlassStyle.of(context);
  if (!g.on || g.sigma < 0.5) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      constraints: constraints,
    );
  }
  final nav = Navigator.of(context);
  final l = MaterialLocalizations.of(context);
  return nav.push(_GlassSheetRoute<T>(
    builder: builder,
    sigma: g.sigma,
    capturedThemes: InheritedTheme.capture(from: context, to: nav.context),
    isScrollControlled: isScrollControlled,
    barrierLabel: l.scrimLabel,
    barrierOnTapHint: l.scrimOnTapHint(l.bottomSheetLabel),
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    constraints: constraints,
  ));
}
