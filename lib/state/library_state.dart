import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models/photo.dart';
import '../domain/services/photo_rules.dart';
import 'data_providers.dart';
import 'settings/view_memory.dart';

/// Bộ lọc / cách xem của Thư viện ảnh.
class LibraryFilter {
  const LibraryFilter({
    this.kind = PhotoKindFilter.all,
    this.tag = '',
    this.mode = PhotoGroupMode.day,
    this.newestFirst = true,
  });

  final PhotoKindFilter kind;

  /// Nhãn ảnh; rỗng = mọi nhãn.
  final String tag;
  final PhotoGroupMode mode;
  final bool newestFirst;

  LibraryFilter copyWith({
    PhotoKindFilter? kind,
    String? tag,
    PhotoGroupMode? mode,
    bool? newestFirst,
  }) =>
      LibraryFilter(
        kind: kind ?? this.kind,
        tag: tag ?? this.tag,
        mode: mode ?? this.mode,
        newestFirst: newestFirst ?? this.newestFirst,
      );
}

class LibraryFilterNotifier extends Notifier<LibraryFilter> {
  static const kKind = 'ui.view.library.kind';
  static const kMode = 'ui.view.library.mode';
  static const kNewest = 'ui.view.library.newest';

  ViewMemory get _m => ref.read(viewMemoryProvider);

  @override
  LibraryFilter build() {
    final m = ref.read(viewMemoryProvider);
    T? byName<T extends Enum>(List<T> values, String? name) =>
        values.where((v) => v.name == name).firstOrNull;
    return LibraryFilter(
      kind: byName(PhotoKindFilter.values, m.text(kKind)) ?? PhotoKindFilter.all,
      mode: byName(PhotoGroupMode.values, m.text(kMode)) ?? PhotoGroupMode.day,
      newestFirst: m.flag(kNewest, fallback: true),
    );
  }

  void setKind(PhotoKindFilter k) {
    state = state.copyWith(kind: k, tag: '');
    _m.setText(kKind, k.name);
  }

  void setTag(String t) => state = state.copyWith(tag: t);

  void setMode(PhotoGroupMode m) {
    state = state.copyWith(mode: m);
    _m.setText(kMode, m.name);
  }

  void toggleSort() {
    state = state.copyWith(newestFirst: !state.newestFirst);
    _m.setFlag(kNewest, state.newestFirst);
  }
}

final libraryFilterProvider =
    NotifierProvider<LibraryFilterNotifier, LibraryFilter>(
        LibraryFilterNotifier.new);

/// Ảnh sau khi lọc (theo nguồn và nhãn), mới/cũ theo bộ lọc.
final libraryPhotosProvider = Provider<List<Photo>>((ref) {
  final f = ref.watch(libraryFilterProvider);
  final list = PhotoRules.filter(ref.watch(photosProvider),
      kind: f.kind, tag: f.tag);
  list.sort((a, b) => PhotoRules.compare(a, b, f.newestFirst));
  return list;
});

/// Ảnh theo đúng thứ tự hiển thị (nhóm → ảnh) — dùng cho khung xem lướt.
final libraryGroupsProvider = Provider<List<PhotoGroup>>((ref) {
  final f = ref.watch(libraryFilterProvider);
  return PhotoRules.group(ref.watch(libraryPhotosProvider),
      mode: f.mode, newestFirst: f.newestFirst);
});

final libraryOrderedProvider = Provider<List<Photo>>(
    (ref) => [for (final g in ref.watch(libraryGroupsProvider)) ...g.photos]);
