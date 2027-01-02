import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/platform/reload_page.dart';
import '../../state/app_lock.dart';
import '../../state/update_state.dart';
import 'update_dialog.dart';

/// Cập nhật app: Android mở cửa sổ tải bản mới, web / iPhone tải lại trang.
Future<void> startAppUpdate(BuildContext context, WidgetRef ref) async {
  if (kIsWeb) {
    reloadPage();
    return;
  }
  final s = ref.read(updateControllerProvider);
  if (s.info == null && !s.checking) {
    unawaited(ref.read(updateControllerProvider.notifier).check());
  }
  await showUpdateDialog(context);
}

/// Dải trên cùng khi máy đang dùng bản cũ: nhắc và nút Cập nhật. Không khóa thì
/// trả nguyên [child].
class OldAppBar extends ConsumerWidget {
  const OldAppBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(appLockProvider.select((s) => s.locked));
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (locked)
          Material(
            color: scheme.surfaceContainerHigh,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline,
                        size: 18, color: scheme.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Bản cũ, chỉ xem được'.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => startAppUpdate(context, ref),
                      child: Text('Cập nhật'.tr),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: locked,
            child: child,
          ),
        ),
      ],
    );
  }
}
