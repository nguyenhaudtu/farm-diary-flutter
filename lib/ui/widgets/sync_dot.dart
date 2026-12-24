import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../state/sync_state.dart';

/// Trạng thái đồng bộ của app.
enum SyncLight { notConnected, notSynced, syncing, synced }

SyncLight syncLightOf(SyncStatus s) {
  if (!s.configured) return SyncLight.notConnected;
  if (s.running) return SyncLight.syncing;
  if (s.lastOk && s.pending == 0 && s.lastAt != null) return SyncLight.synced;
  return SyncLight.notSynced;
}

/// Chấm trạng thái đồng bộ cạnh chữ "Hôm nay":
/// đỏ = chưa đồng bộ, vàng = đang đồng bộ, xanh = đã hoàn tất, xám = chưa kết nối.
/// Chạm vào để đồng bộ ngay.
class SyncDot extends ConsumerWidget {
  const SyncDot({super.key, this.pad = 8});

  /// Lề quanh chấm (vùng chạm).
  final double pad;

  static double sizeOf(double pad) => 12 + pad * 2;

  static const red = Color(0xFFE53935);
  static const yellow = Color(0xFFFFB300);
  static const green = Color(0xFF2E9E4F);

  static Color colorOf(SyncLight l, Color grey) => switch (l) {
        SyncLight.notSynced => red,
        SyncLight.syncing => yellow,
        SyncLight.synced => green,
        SyncLight.notConnected => grey,
      };

  static String textOf(SyncLight l) => switch (l) {
        SyncLight.notSynced => 'Chưa đồng bộ. Chạm để đồng bộ ngay.'.tr,
        SyncLight.syncing => 'Đang đồng bộ…'.tr,
        SyncLight.synced => 'Đã đồng bộ xong. Chạm để đồng bộ lại.'.tr,
        SyncLight.notConnected =>
          'Chưa kết nối Google Sheets (Cài đặt › Kết nối).'.tr,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final light = syncLightOf(ref.watch(syncServiceProvider));
    final grey = Theme.of(context).colorScheme.outline;
    final color = colorOf(light, grey);
    final msg = ref.watch(syncServiceProvider).message;
    return Tooltip(
      message: light == SyncLight.notSynced && msg.isNotEmpty
          ? '${textOf(light)}\n$msg'
          : textOf(light),
      child: InkResponse(
        radius: 18,
        onTap: light == SyncLight.syncing || light == SyncLight.notConnected
            ? null
            : () => ref.read(syncServiceProvider.notifier).syncNow(),
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
