import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format/vn_text.dart';
import '../data/repositories/garden_repository.dart';
import '../domain/models/stock_item.dart';
import 'data_providers.dart';
import 'db_providers.dart';

/// Một nhóm phân loại và số mặt hàng đang dùng.
class ItemGroupInfo {
  const ItemGroupInfo(this.name, this.count, {this.system = false});

  final String name;
  final int count;

  /// Nhóm dùng để lọc theo loại việc (không đổi tên / xóa).
  final bool system;
}

/// Nhóm của một loại hàng: nhóm đang có trên mặt hàng + nhóm tự thêm
/// (kể cả chưa có mặt hàng) + 3 nhóm hệ thống, xếp theo tên.
final itemGroupsProvider =
    Provider.family<List<ItemGroupInfo>, StockKind>((ref, kind) {
  final items = ref.watch(stockItemsProvider).where((i) => i.kind == kind);
  final custom = ref.watch(_customGroupsProvider(kind)).value ?? const [];
  final counts = <String, int>{};
  for (final i in items) {
    if (i.group == 'Khác') continue;
    counts[i.group] = (counts[i.group] ?? 0) + 1;
  }
  final names = <String>{...counts.keys, ...custom};
  if (kind == StockKind.pesticide) {
    names.addAll(GardenRepository.systemGroups);
  } else {
    names.addAll({'Phân bón gốc'}.where(counts.containsKey));
  }
  final seen = <String>{};
  final out = <ItemGroupInfo>[
    for (final n in names)
      if (seen.add(VnText.fold(n)))
        ItemGroupInfo(n, counts[n] ?? 0,
            system: GardenRepository.systemGroups.contains(n)),
  ]..sort((a, b) => VnText.compare(a.name, b.name));
  return out;
});

final _customGroupsProvider =
    StreamProvider.family<List<String>, StockKind>((ref, kind) => ref
        .watch(settingsRepositoryProvider)
        .watch<List<dynamic>>(GardenRepository.kGroups(kind))
        .map((raw) => [for (final g in raw ?? const []) '$g']));