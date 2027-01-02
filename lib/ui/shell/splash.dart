import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../state/settings/app_settings.dart';
import '../widgets/app_logo.dart';

/// Bật màn hình khởi động (test ghi đè thành false).
final splashEnabledProvider = Provider<bool>((ref) => true);

/// Màn hình khởi động 1 giây, phủ trên app lúc mở mới.
/// Logo nổi lên giữa màn hình → trượt sang trái, tên ứng dụng trượt từ dưới
/// logo ra bên phải → mờ vào app. App dựng bên dưới lúc logo và tên đã đứng yên
/// ([SplashView.settled]) nên khung hình nặng không làm khựng chuyển động.
class SplashHost extends ConsumerStatefulWidget {
  const SplashHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SplashHost> createState() => _SplashHostState();
}

class _SplashHostState extends ConsumerState<SplashHost>
    with TickerProviderStateMixin {
  /// Mỗi khung hình tiến tối đa chừng này: máy chậm thì chạy lâu hơn chứ không
  /// nhảy cóc mất chuyển động.
  static const _maxStep = Duration(milliseconds: 34);

  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1000));
  late bool _on = ref.read(splashEnabledProvider);
  late bool _app = !_on;
  Ticker? _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    if (!_on) return;
    // Chạy sau khung hình đầu (khung nặng nhất) để chuyển động không bị khựng.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Máy tắt hiệu ứng chuyển động: vào thẳng app.
      if (MediaQuery.disableAnimationsOf(context)) return _finish();
      _ticker = createTicker(_tick)..start();
    });
  }

  void _tick(Duration now) {
    final dt = now - _last;
    _last = now;
    _c.value += (dt > _maxStep ? _maxStep : dt).inMicroseconds /
        _c.duration!.inMicroseconds;
    if (!_app && _c.value >= SplashView.settled) setState(() => _app = true);
    if (_c.value >= 1) _finish();
  }

  void _finish() {
    _ticker?.stop();
    setState(() {
      _app = true;
      _on = false;
    });
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        textDirection: TextDirection.ltr,
        fit: StackFit.expand,
        children: [
          _app ? widget.child : const SizedBox.shrink(),
          if (_on)
            IgnorePointer(
              child: RepaintBoundary(
                child: SplashView(
                    progress: _c,
                    logo: AppLogo.of(ref.watch(
                        appSettingsProvider.select((s) => s.logo)))),
              ),
            ),
        ],
      );
}

class SplashView extends StatelessWidget {
  const SplashView({super.key, required this.progress, required this.logo});

  final Animation<double> progress;
  final AppLogo logo;

  /// Từ đây logo và tên đứng yên tới lúc mờ đi.
  static const settled = 0.76;

  static const _logo = 84.0;
  static const _gap = 14.0;

  /// Chữ chui dưới logo chừng này để không lộ mép lúc bắt đầu trượt.
  static const _tuck = 20.0;

  /// Chỗ chừa quanh chữ cho bóng đổ không bị khung cắt xén.
  static const _room = 28.0;

  /// Bóng đổ xuống dưới: lớp xa mềm + lớp sát chân. Nền Tối cần bóng đậm hơn.
  static List<BoxShadow> shadows(bool dark, {double scale = 1}) => [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.50 : 0.24),
          offset: Offset(0, 12 * scale),
          blurRadius: 22 * scale,
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.38 : 0.18),
          offset: Offset(0, 3 * scale),
          blurRadius: 5 * scale,
        ),
      ];

  static double _part(double t, double from, double to, Curve c) =>
      c.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final name = TextPainter(
      text: TextSpan(
        text: 'Farm Diary',
        style: (theme.textTheme.headlineMedium ?? const TextStyle()).copyWith(
            fontSize: 32,
            height: 1.2,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final textW = name.width, textH = name.height;
    final style = (name.text! as TextSpan).style;
    name.dispose();
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = progress.value;
        final rise = _part(t, 0, 0.36, Curves.easeOutCubic);
        final slide = _part(t, 0.36, 0.74, Curves.easeInOutCubic);
        final out = _part(t, 0.88, 1, Curves.easeOut);
        return Opacity(
          opacity: 1 - out,
          child: ColoredBox(
            color: AppTheme.page(theme),
            child: LayoutBuilder(builder: (context, c) {
              final midX = c.maxWidth / 2, midY = c.maxHeight / 2;
              const total = _logo + _gap;
              // Logo từ giữa màn hình sang đầu cụm logo + tên.
              final x0 = midX - _logo / 2;
              final x1 = midX - (total + textW) / 2;
              final x = x0 + (x1 - x0) * slide;
              // Khung cắt bắt đầu dưới logo: chữ chỉ lộ phần đã ra khỏi logo.
              final clipL = x + _logo - _tuck;
              const lead = _tuck + _gap;
              return Stack(children: [
                Positioned(
                  left: clipL,
                  top: midY - textH / 2 - _room,
                  width: lead + textW + _room,
                  height: textH + _room * 2,
                  child: ClipRect(
                    child: Opacity(
                      opacity: _part(slide, 0, 0.35, Curves.linear),
                      child: Transform.translate(
                        offset: Offset(lead - (textW + lead) * (1 - slide), 0),
                        child: OverflowBox(
                          alignment: Alignment.centerLeft,
                          minHeight: 0,
                          maxWidth: double.infinity,
                          child: Text('Farm Diary',
                              maxLines: 1,
                              softWrap: false,
                              textScaler: TextScaler.noScaling,
                              style: style?.copyWith(
                                  decoration: TextDecoration.none,
                                  shadows: shadows(dark, scale: 0.55))),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: x,
                  top: midY - _logo / 2 + 36 * (1 - rise),
                  child: Opacity(
                    opacity: rise,
                    child: Transform.scale(
                      scale: 0.8 + 0.2 * rise,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          // Cùng góc bo với nền logo (40/180).
                          borderRadius:
                              BorderRadius.circular(_logo * 40 / 180),
                          boxShadow: shadows(dark),
                        ),
                        child: AppLogoView(logo, size: _logo),
                      ),
                    ),
                  ),
                ),
              ]);
            }),
          ),
        );
      },
    );
  }
}
