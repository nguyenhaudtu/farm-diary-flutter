import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../state/db_providers.dart';
import '../../widgets/common.dart' show GroupHeader;

/// Gợi ý khi CSDL trống: nạp dữ liệu mẫu để thử.
class OvEmptyDataCard extends ConsumerStatefulWidget {
  const OvEmptyDataCard({super.key});

  @override
  ConsumerState<OvEmptyDataCard> createState() => _OvEmptyDataCardState();
}

class _OvEmptyDataCardState extends ConsumerState<OvEmptyDataCard> {
  bool _busy = false;

  Future<void> _seed() async {
    setState(() => _busy = true);
    try {
      await ref.read(demoSeederProvider).run();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GroupHeader('Chưa có dữ liệu'.tr),
            Text(
                'Dữ liệu được lưu ngay trên máy. Bạn có thể nạp dữ liệu mẫu để thử các trang, rồi xóa ở Cài đặt › Dữ liệu mẫu.'
                    .tr),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _seed,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.dataset_outlined),
              label: Text(_busy ? 'Đang nạp…'.tr : 'Nạp dữ liệu mẫu'.tr),
            ),
          ],
        ),
      ),
    );
  }
}
