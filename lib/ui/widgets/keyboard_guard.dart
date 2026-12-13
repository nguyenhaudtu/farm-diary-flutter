import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Bật / tắt bộ canh bàn phím (kiểm thử tắt để không có hẹn giờ treo).
final keyboardGuardEnabledProvider = Provider<bool>((ref) => true);

/// Khắc phục lỗi Android: bàn phím đã tắt nhưng ứng dụng vẫn "nhớ" chiều cao
/// bàn phím → để lại khoảng đen ở đáy màn hình cho tới khi thoát app.
///
/// Khi chiều cao bàn phím > 0 mà không có ô nhập nào đang được chọn (bàn phím
/// không thể còn mở), sau một lúc chờ ngắn thì: (1) gửi lệnh ẩn bàn phím,
/// (2) nếu vẫn kẹt, bắt Android tính lại phần đệm hệ thống (`requestApplyInsets`).
class KeyboardGuard extends ConsumerStatefulWidget {
  const KeyboardGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<KeyboardGuard> createState() => _KeyboardGuardState();
}

class _KeyboardGuardState extends ConsumerState<KeyboardGuard>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('farm_diary/window');
  static const _wait = Duration(milliseconds: 600);

  Timer? _timer;
  int _stage = 0;

  bool get _enabled =>
      ref.read(keyboardGuardEnabledProvider) &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  bool get _keyboardShown =>
      View.of(context).viewInsets.bottom > 0;

  bool get _textFocused {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx?.findAncestorStateOfType<EditableTextState>() != null;
  }

  @override
  void didChangeMetrics() => _arm();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _arm();
  }

  void _arm() {
    if (!_enabled) return;
    _timer?.cancel();
    if (!_keyboardShown) {
      _stage = 0;
      return;
    }
    _timer = Timer(_wait, _check);
  }

  Future<void> _check() async {
    if (!mounted || !_keyboardShown || _textFocused) {
      _stage = 0;
      return;
    }
    // Bàn phím không thể còn mở (không có ô nhập nào đang chọn) mà chiều cao
    // vẫn > 0: đang kẹt.
    if (_stage == 0) {
      _stage = 1;
      await SystemChannels.textInput
          .invokeMethod<void>('TextInput.hide')
          .catchError((Object _) {});
    } else {
      try {
        await _channel.invokeMethod<void>('refreshInsets');
      } on MissingPluginException {
        // Bản không có cầu nối native: bỏ qua.
      } on PlatformException {
        // Bỏ qua.
      }
    }
    if (mounted && _keyboardShown && _stage < 4) {
      _stage++;
      _timer = Timer(_wait, _check);
    } else {
      _stage = 0;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
