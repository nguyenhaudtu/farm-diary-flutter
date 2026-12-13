import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../state/data_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../domain/models/photo.dart';
import '../../../state/db_providers.dart';
import '../../forms/photo_save.dart';
import 'photo_info.dart';
import '../../../core/i18n/i18n.dart';

/// Ảnh nhỏ theo id dữ liệu (ô màu nếu chưa có).
class PhotoThumb extends ConsumerWidget {
  const PhotoThumb({super.key, required this.photo, this.cacheWidth = 260});

  final Photo photo;

  /// Bề ngang giải mã (px): lưới nhỏ, khung xem thì lớn hơn cho nét.
  final int cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = photo.localPath;
    final bytes = local == null ? null : ref.watch(imageThumbProvider(local)).value;
    if (bytes == null || bytes.isEmpty) {
      return ColoredBox(color: Color(photo.colorValue));
    }
    // Giải mã nhỏ (đủ xem ở ô lưới) → co giãn mượt, ít tốn bộ nhớ.
    return Image.memory(bytes,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low);
  }
}

/// Ảnh gốc; trong lúc đọc hiện ảnh nhỏ bên dưới để chuyển mượt.
class PhotoFull extends ConsumerWidget {
  const PhotoFull({super.key, required this.photo, this.fit = BoxFit.contain});

  final Photo photo;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = photo.localPath;
    if (local == null) {
      return ColoredBox(
        color: Color(photo.colorValue),
        child: const Center(
            child: Icon(Icons.image_outlined, size: 48, color: Colors.white70)),
      );
    }
    final thumb = ref.watch(imageThumbProvider(local)).value;
    final full = ref.watch(imageFullProvider(local)).value;
    final bytes = (full != null && full.isNotEmpty) ? full : thumb;
    if (bytes == null || bytes.isEmpty) {
      return ColoredBox(color: Color(photo.colorValue));
    }
    return Image.memory(bytes, fit: fit, gaplessPlayback: true);
  }
}

/// Mở khung xem ảnh gốc toàn màn hình tại ảnh [index] của [photos].
Future<void> showPhotoViewer(
  BuildContext context,
  List<Photo> photos,
  int index,
) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (c, a, s) => FadeTransition(
        opacity: a,
        child: PhotoViewer(photos: photos, initialIndex: index),
      ),
    ),
  );
}

class PhotoViewer extends ConsumerStatefulWidget {
  const PhotoViewer({super.key, required this.photos, this.initialIndex = 0});

  final List<Photo> photos;
  final int initialIndex;

  @override
  ConsumerState<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<PhotoViewer> {
  late final PageController _pages =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  bool _zoomed = false;
  bool _chrome = true;

  List<Photo> get _photos => widget.photos;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final next = (_index + delta).clamp(0, _photos.length - 1);
    if (next == _index) return;
    _pages.animateToPage(next,
        duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    if (_photos.isEmpty) return const SizedBox.shrink();
    final photo = _photos[_index];
    final theme = Theme.of(context);

    // Giữ ảnh gốc của ảnh trước / sau trong bộ nhớ để lướt mượt.
    for (final i in [_index - 1, _index + 1]) {
      if (i >= 0 && i < _photos.length) {
        final local = _photos[i].localPath;
        if (local != null) ref.watch(imageFullProvider(local));
      }
    }

    final wide = MediaQuery.sizeOf(context).width >= 900;
    final shadow = [Shadow(blurRadius: 6, color: Colors.black.withValues(alpha: 0.6))];

    return Focus(
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _go(-1);
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
          _go(1);
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Row(children: [
         Expanded(child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: _photos.length,
              physics: _zoomed
                  ? const NeverScrollableScrollPhysics()
                  : const PageScrollPhysics(),
              onPageChanged: (i) => setState(() {
                _index = i;
                _zoomed = false;
              }),
              itemBuilder: (c, i) => _ZoomPage(
                key: ValueKey(_photos[i].id),
                photo: _photos[i],
                onZoom: (z) {
                  if (z != _zoomed) setState(() => _zoomed = z);
                },
                onTap: () => setState(() => _chrome = !_chrome),
                onSwipeUp: () => wide ? null : showPhotoInfo(context, _photos[i]),
              ),
            ),
            if (_chrome) ...[
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: SafeArea(
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Đóng (Esc)'.tr,
                        color: Colors.white,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                      Expanded(
                        child: Text(
                          '${_index + 1} / ${_photos.length}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              shadows: shadow),
                        ),
                      ),
                      if (!wide)
                      IconButton(
                        tooltip: 'Thông tin (vuốt lên)'.tr,
                        color: Colors.white,
                        onPressed: () => showPhotoInfo(context, photo),
                        icon: const Icon(Icons.info_outline_rounded),
                      ),
                      IconButton(
                        tooltip: 'Tải về máy'.tr,
                        color: Colors.white,
                        onPressed: () => savePhotoToDevice(context, ref, photo),
                        icon: const Icon(Icons.file_download_outlined),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          photo.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              shadows: shadow),
                        ),
                        Text(
                          [
                            VnFormat.fullDate(photo.date),
                            photo.source.label,
                            if (photo.tag.isNotEmpty) photo.tag,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white70, shadows: shadow),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_index > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'Ảnh trước'.tr,
                    color: Colors.white,
                    onPressed: () => _go(-1),
                    icon: const Icon(Icons.chevron_left_rounded, size: 36),
                  ),
                ),
              if (_index < _photos.length - 1)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Ảnh sau'.tr,
                    color: Colors.white,
                    onPressed: () => _go(1),
                    icon: const Icon(Icons.chevron_right_rounded, size: 36),
                  ),
                ),
            ],
          ],
        )),
        // Màn rộng: thông tin ảnh hiện sẵn bên phải (không cần vuốt lên).
        if (wide)
          Container(
            width: 380,
            color: theme.colorScheme.surface,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: PhotoInfoSheet(key: ValueKey(photo.id), photo: photo),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Một trang ảnh: phóng to bằng hai ngón / lăn chuột, chạm để ẩn hiện thanh.
class _ZoomPage extends StatefulWidget {
  const _ZoomPage({
    super.key,
    required this.photo,
    required this.onZoom,
    required this.onTap,
    required this.onSwipeUp,
  });

  final Photo photo;
  final ValueChanged<bool> onZoom;
  final VoidCallback onTap;

  /// Vuốt một ngón từ dưới lên (khi chưa phóng to) → mở thông tin ảnh.
  final VoidCallback onSwipeUp;

  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final _controller = TransformationController();
  Offset? _down;
  Duration _downAt = Duration.zero;
  int _pointers = 0;
  bool _multi = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      // Con trỏ thô nên không tranh chấp với phóng to / lướt ngang.
      onPointerDown: (e) {
        _pointers++;
        if (_pointers == 1) {
          _down = e.position;
          _downAt = e.timeStamp;
          _multi = false;
        } else {
          _multi = true;
        }
      },
      onPointerUp: (e) {
        final start = _down;
        _pointers = (_pointers - 1).clamp(0, 10);
        if (_pointers > 0 || start == null) return;
        _down = null;
        final d = e.position - start;
        final fast = (e.timeStamp - _downAt) < const Duration(milliseconds: 700);
        final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
        if (!_multi && !zoomed && fast && d.dy < -70 && d.dy.abs() > d.dx.abs() * 1.5) {
          widget.onSwipeUp();
        }
      },
      onPointerCancel: (_) {
        _pointers = 0;
        _down = null;
      },
      child: GestureDetector(
      onTap: widget.onTap,
      onDoubleTap: () {
        final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
        _controller.value = zoomed
            ? Matrix4.identity()
            : Matrix4.diagonal3Values(2.5, 2.5, 1);
        widget.onZoom(!zoomed);
      },
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1,
        maxScale: 6,
        onInteractionEnd: (_) =>
            widget.onZoom(_controller.value.getMaxScaleOnAxis() > 1.01),
        child: SizedBox.expand(child: PhotoFull(photo: widget.photo)),
      ),
      ),
    );
  }
}


/// Ảnh đính kèm của một ca, đầu trang chi tiết: thu nhỏ, xếp 2 hình cạnh nhau;
/// bấm mở xem lớn (có vuốt qua lại giữa các ảnh của ca).
class ShiftPhotoStrip extends ConsumerWidget {
  const ShiftPhotoStrip({super.key, required this.shiftId});

  final String shiftId;

  static const _maxShown = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = [
      for (final p in ref.watch(photosProvider))
        if (p.shiftId == shiftId) p,
    ];
    if (photos.isEmpty) return const SizedBox.shrink();
    final shown = photos.take(_maxShown).toList();
    final extra = photos.length - shown.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(builder: (context, c) {
        const gap = 6.0;
        final w = (c.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, p) in shown.indexed)
              SizedBox(
                width: shown.length == 1 ? c.maxWidth : w,
                height: shown.length == 1 ? 240 : 160,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Material(
                    color: Color(p.colorValue),
                    child: InkWell(
                      onTap: () => showPhotoViewer(context, photos, i),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PhotoThumb(photo: p),
                          if (extra > 0 && i == shown.length - 1)
                            ColoredBox(
                              color: Colors.black54,
                              child: Center(
                                child: Text('+$extra',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}


