import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/choice_style.dart';
import '../../core/theme/glass_style.dart';
import 'app_popups.dart';
import 'glass.dart';

/// Cửa sổ giới thiệu bản mới (Cập nhật ứng dụng, Có gì mới). Màn lớn: cao hết
/// cạnh trên dưới, nằm giữa, hai cột. Điện thoại: gần kín màn hình.
Future<void> showReleaseWindow(BuildContext context, WidgetBuilder builder) =>
    showAppDialog<void>(
      context: context,
      useSafeArea: false, // màn lớn sát cạnh; điện thoại tự chừa bên dưới
      builder: (context) {
        final mq = MediaQuery.of(context);
        // Điện thoại xoay ngang cũng rộng nhưng thấp: vẫn mở gần kín màn hình.
        final wide = mq.size.shortestSide >= 600;
        final safe = mq.padding;
        const gap = 12.0;
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          shape: const RoundedRectangleBorder(),
          constraints: const BoxConstraints(),
          insetPadding: wide
              ? EdgeInsets.zero
              : EdgeInsets.fromLTRB(
                  math.max(gap, safe.left),
                  math.max(gap, safe.top + 4),
                  math.max(gap, safe.right),
                  math.max(gap, safe.bottom + 4)),
          child: SizedBox(
            width: wide
                ? math.min(_wideWidth, mq.size.width - 48)
                : double.infinity,
            height: double.infinity,
            child: GlassPopupFrame(
              radius: wide ? 0 : 28,
              // Điện thoại: khung đã né thanh trạng thái, bên trong khỏi chừa nữa.
              child: wide
                  ? Builder(builder: builder)
                  : MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      removeBottom: true,
                      removeLeft: true,
                      removeRight: true,
                      child: Builder(builder: builder)),
            ),
          ),
        );
      },
    );

const _wideWidth = 960.0;

/// Một đoạn ghi chú: các dòng của một phiên bản ([title] rỗng = chỉ một bản).
typedef ReleaseSection = ({String title, List<String> lines});

/// Đọc ghi chú dạng chữ: dòng `- …` / `• …` là một thay đổi; dòng chỉ có số
/// phiên bản (nhiều bản gộp lại) mở một đoạn mới.
List<ReleaseSection> parseReleaseNotes(String notes) {
  final version = RegExp(r'^\d+(\.\d+)+$');
  final bullet = RegExp(r'^\s*[-*•]\s*');
  final out = <ReleaseSection>[];
  for (final raw in notes.split('\n')) {
    final l = raw.replaceFirst(bullet, '').trim();
    if (l.isEmpty) continue;
    if (version.hasMatch(l)) {
      out.add((title: l, lines: []));
    } else {
      if (out.isEmpty) out.add((title: '', lines: []));
      out.last.lines.add(l);
    }
  }
  return out;
}

/// Bố cục cửa sổ: đầu (vòng tròn phiên bản, tiêu đề), giữa cuộn (mỗi thay đổi
/// một thẻ), đáy cố định ([footer]). Cửa sổ rộng: phần đầu thành cột bên trái.
class ReleaseLayout extends StatelessWidget {
  const ReleaseLayout({
    super.key,
    required this.version,
    required this.title,
    required this.subtitle,
    required this.sections,
    required this.footer,
    this.tail = const [],
  });

  final String version;
  final String title;
  final String subtitle;
  final List<ReleaseSection> sections;

  /// Thêm cuối danh sách (lỗi, lời nhắc).
  final List<Widget> tail;
  final Widget footer;

  /// Hàng nút ở đáy cùng khoảng đệm.
  static const _footerHeight = 78.0;

  static double _textHeight(
      BuildContext context, String s, TextStyle? style, double width) {
    final p = TextPainter(
      text: TextSpan(
          text: s, style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(0, width));
    final h = p.height;
    p.dispose();
    return h;
  }

  /// Độ to của phần đầu (0 nhỏ nhất – 1 to nhất) vừa với [room] còn dư.
  double _headScale(BuildContext context, double width, double room) {
    final text = Theme.of(context).textTheme;
    final sub = subtitle.isEmpty
        ? 0.0
        : _textHeight(context, 'A', text.bodyMedium, width);
    double height(double k) {
      double by(double small, double big) => small + (big - small) * k;
      return by(12, 34) +
          by(60, 148) +
          by(6, 20) +
          _textHeight(
              context,
              title,
              text.headlineSmall?.copyWith(
                  fontSize: by(18, 28),
                  height: 1.25,
                  fontWeight: FontWeight.w800),
              width - 40) +
          (subtitle.isEmpty ? 0 : by(1, 6) + sub) +
          by(10, 28);
    }

    if (height(1) <= room) return 1;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 7; i++) {
      final mid = (lo + hi) / 2;
      height(mid) <= room ? lo = mid : hi = mid;
    }
    return lo;
  }

  /// Chiều cao cần để hiện hết các thẻ mà không phải cuộn.
  double _contentHeight(BuildContext context, double width) {
    final theme = Theme.of(context);
    double text(String s, TextStyle? style) =>
        _textHeight(context, s, style, width - 64);

    var h = 26.0 + (tail.isEmpty ? 0 : 22);
    for (final s in sections) {
      if (s.title.isNotEmpty) h += 10 + text(s.title, theme.textTheme.titleSmall);
      for (final l in s.lines) {
        final n = _splitNote(l);
        h += 38 + text(n.body, _noteBodyStyle(theme));
        if (n.title != null) h += 4 + text(n.title!, _noteTitleStyle(theme));
      }
    }
    return h;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return LayoutBuilder(builder: (context, c) {
      // Điện thoại xoay ngang: phần đầu thu thành một hàng để còn chỗ cho thẻ.
      final low = c.maxHeight < 480;
      final safe = MediaQuery.paddingOf(context);
      final top = safe.top;
      // Phần đầu to nhỏ theo chỗ còn dư: ít thay đổi thì to, nhiều thì nhỏ lại.
      final room = c.maxHeight - top - safe.bottom - _footerHeight -
          _contentHeight(context, c.maxWidth);
      final side = !low && c.maxWidth >= 640;
      final k = low || side ? 0.0 : _headScale(context, c.maxWidth, room);
      double by(double small, double big) => small + (big - small) * k;
      final names = [
        Text(title,
            textAlign: low ? TextAlign.start : TextAlign.center,
            style: (low
                    ? theme.textTheme.titleMedium
                    : theme.textTheme.headlineSmall
                        ?.copyWith(
                            fontSize: side ? 26 : by(18, 28), height: 1.25))
                ?.copyWith(fontWeight: FontWeight.w800)),
        if (subtitle.isNotEmpty) ...[
          SizedBox(height: low ? 0 : (side ? 8 : by(1, 6))),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ];
      final tint = scheme.primary.withValues(alpha: dark ? 0.16 : 0.13);
      final body = [
        Expanded(
          child: Scrollbar(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, (side ? top : 0) + 16, 16, 10),
              children: [
                for (final s in sections) ...[
                  if (s.title.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                      child: Text(s.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.primary)),
                    ),
                  for (final l in s.lines) _NoteCard(l),
                ],
                ...tail,
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, low ? 6 : 10, 16, low ? 8 : 16),
            child: footer,
          ),
        ),
      ];
      if (side) {
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: (c.maxWidth * 0.36).clamp(230.0, 340.0),
            child: ColoredBox(
              color: tint,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _VersionRing(version, size: 168),
                    const SizedBox(height: 24),
                    ...names,
                  ],
                ),
              ),
            ),
          ),
          Expanded(child: Column(children: body)),
        ]);
      }
      return Column(children: [
        ColoredBox(
          color: tint,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                20, top + (low ? 10 : by(12, 34)), 20, low ? 10 : by(10, 28)),
            child: SizedBox(
              width: double.infinity,
              child: low
                  ? Row(children: [
                      _VersionRing(version, size: 52),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: names)),
                    ])
                  : Column(children: [
                      _VersionRing(version, size: by(60, 148)),
                      SizedBox(height: by(6, 20)),
                      ...names,
                    ]),
            ),
          ),
        ),
        ...body,
      ]);
    });
  }
}

/// Tách "Tên mục: nội dung"; không có tên mục thì [title] null.
({String? title, String body}) _splitNote(String line) {
  final i = line.indexOf(': ');
  final title = i > 0 && i <= 40 ? line.substring(0, i) : null;
  var body = title == null ? line : line.substring(i + 2);
  if (body.isNotEmpty) body = body[0].toUpperCase() + body.substring(1);
  return (title: title, body: body);
}

TextStyle? _noteTitleStyle(ThemeData t) =>
    t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800);
TextStyle? _noteBodyStyle(ThemeData t) =>
    t.textTheme.bodyMedium?.copyWith(height: 1.4);

/// Vòng tròn viền nhạt, giữa là số phiên bản rút gọn.
class _VersionRing extends StatelessWidget {
  const _VersionRing(this.version, {required this.size});

  final String version;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
            color: scheme.primary.withValues(alpha: 0.22), width: size * 0.08),
      ),
      child: FittedBox(
        child: Text(
          version.split('.').take(2).join('.'),
          style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: scheme.primary),
        ),
      ),
    );
  }
}

/// Một thay đổi. "Tên mục: nội dung" → tên mục đậm, nội dung ở dưới.
class _NoteCard extends StatelessWidget {
  const _NoteCard(this.line);

  final String line;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final (:title, :body) = _splitNote(line);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: GlassStyle.of(context).on
          ? ChoiceStyle.of(context).tile(false)
          : BoxDecoration(
              color: dark ? scheme.surfaceContainerHigh : Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.25 : 0.07),
                    blurRadius: 10,
                    offset: const Offset(0, 3)),
              ],
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(title, style: _noteTitleStyle(theme)),
            const SizedBox(height: 4),
          ],
          Text(body,
              style: _noteBodyStyle(theme)?.copyWith(
                  color: title == null ? null : scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
