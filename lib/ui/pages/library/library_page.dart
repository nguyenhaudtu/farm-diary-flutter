import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/image_repository.dart';
import '../../../domain/models/photo.dart';
import '../../../domain/services/photo_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../state/library_state.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/navigation/detail_state.dart';
import '../../details/master_detail.dart';
import '../../forms/form_kit.dart';
import '../../widgets/common.dart';
import '../../widgets/auto_hide_bar.dart';
import '../../widgets/function_strip.dart' show StripAction;
import '../../widgets/pill_segmented.dart';
import 'photo_viewer.dart';
import '../../../core/i18n/i18n.dart';

/// Thư viện ảnh: lọc, xem Ngày / Tuần / Tháng, lưới 3 cột có dải tên.
class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MasterDetail(
      tab: AppTab.library,
      emptyText: 'Chọn một ảnh để xem lớn.'.tr,
      emptyIcon: Icons.photo_outlined,
      master: _LibraryBody(),
    );
  }
}

class _LibraryBody extends ConsumerWidget {
  const _LibraryBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(photosProvider);
    final groups = ref.watch(libraryGroupsProvider);
    // Thanh Ngày / Tuần / Tháng nằm liền kề thanh điều hướng; thanh lọc nguồn ở trên nó.
    final f = ref.watch(libraryFilterProvider);
    final lib = ref.read(libraryFilterProvider.notifier);
    final tags = PhotoRules.tags(PhotoRules.filter(all, kind: f.kind));
    return FunctionBarLayout(
      barActions: [
        for (final (m, icon) in [
          (PhotoGroupMode.values[0], Icons.today_outlined),
          (PhotoGroupMode.values[1], Icons.view_week_outlined),
          (PhotoGroupMode.values[2], Icons.calendar_month_outlined),
        ])
          StripAction(icon, m.label, () => lib.setMode(m), on: f.mode == m),
      ],
      filterActions: [
        for (final (k, icon) in [
          (PhotoKindFilter.all, Icons.photo_library_outlined),
          (PhotoKindFilter.pesticide, Icons.science_outlined),
          (PhotoKindFilter.supply, Icons.handyman_outlined),
          (PhotoKindFilter.shift, Icons.event_note_outlined),
        ])
          StripAction(icon, k.label, () => lib.setKind(k), on: f.kind == k),
        const StripAction.divider(),
        StripAction(
            Icons.label_outline_rounded,
            f.tag.isEmpty ? 'Lọc theo nhãn'.tr : 'Nhãn: {0}'.trf([f.tag]),
            tags.isEmpty
                ? null
                : () => const _ModeBar()._pickTag(context, ref, tags),
            on: f.tag.isNotEmpty),
        StripAction(
            f.newestFirst
                ? Icons.arrow_downward_rounded
                : Icons.arrow_upward_rounded,
            f.newestFirst ? 'Mới nhất trước'.tr : 'Cũ nhất trước'.tr,
            lib.toggleSort),
        StripAction(Icons.storage_outlined, 'Bộ nhớ ảnh'.tr,
            () => showImageCacheSheet(context, ref)),
      ],
      filter: _FilterBar(all: all),
      bar: const _ModeBar(),
      child: all.isEmpty
          ? EmptyHint('Chưa có ảnh nào.'.tr,
              icon: Icons.photo_library_outlined)
          : groups.isEmpty
              ? EmptyHint('Không có ảnh khớp bộ lọc.'.tr,
                  icon: Icons.filter_alt_off_outlined)
              : _Grid(groups: groups),
    );
  }
}

/// Lọc theo nguồn: 4 nút bằng nhau, vừa bề ngang (không cuộn, không đổi chiều rộng).
class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.all});

  final List<Photo> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(libraryFilterProvider);
    final notifier = ref.read(libraryFilterProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
      child: Row(
        children: [
          for (final (i, k) in PhotoKindFilter.values.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: ChoiceChip(
                label: SizedBox(
                  width: double.infinity,
                  child: Text(k.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                labelPadding: EdgeInsets.zero,
                selected: f.kind == k,
                onSelected: (_) => notifier.setKind(k),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ngày / Tuần / Tháng + nhãn (1 nút) + thứ tự + bộ nhớ ảnh.
class _ModeBar extends ConsumerWidget {
  const _ModeBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(libraryFilterProvider);
    final notifier = ref.read(libraryFilterProvider.notifier);
    final all = ref.watch(photosProvider);
    final tags = PhotoRules.tags(PhotoRules.filter(all, kind: f.kind));
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: PillSegmented(
            labels: [for (final m in PhotoGroupMode.values) m.label],
            index: f.mode.index,
            onChanged: (i) => notifier.setMode(PhotoGroupMode.values[i]),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: f.tag.isEmpty ? 'Lọc theo nhãn'.tr : 'Nhãn: {0}'.trf([f.tag]),
          isSelected: f.tag.isNotEmpty,
          style: f.tag.isEmpty
              ? null
              : IconButton.styleFrom(
                  backgroundColor: scheme.secondaryContainer),
          onPressed: tags.isEmpty ? null : () => _pickTag(context, ref, tags),
          icon: const Icon(Icons.label_outline_rounded),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: f.newestFirst ? 'Mới nhất trước'.tr : 'Cũ nhất trước'.tr,
          onPressed: notifier.toggleSort,
          icon: Icon(f.newestFirst
              ? Icons.arrow_downward_rounded
              : Icons.arrow_upward_rounded),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Bộ nhớ ảnh'.tr,
          onPressed: () => showImageCacheSheet(context, ref),
          icon: const Icon(Icons.storage_outlined),
        ),
      ],
    );
  }

  /// Một nút duy nhất cho mọi nhãn: chọn trong bảng (Mọi nhãn / Mặt sau / …).
  void _pickTag(BuildContext context, WidgetRef ref, List<String> tags) {
    final notifier = ref.read(libraryFilterProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final cur = ref.watch(libraryFilterProvider).tag;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 0, 20, 20 + MediaQuery.paddingOf(ctx).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Lọc theo nhãn ảnh'.tr,
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('Mọi nhãn'.tr),
                    selected: cur.isEmpty,
                    onSelected: (_) {
                      notifier.setTag('');
                      Navigator.pop(ctx);
                    },
                  ),
                  for (final t in tags)
                    ChoiceChip(
                      label: Text(t),
                      selected: cur == t,
                      onSelected: (_) {
                        notifier.setTag(t);
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      }),
    );
  }
}
class _Grid extends ConsumerWidget {
  const _Grid({required this.groups});

  final List<PhotoGroup> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordered = ref.watch(libraryOrderedProvider);
    final indexOf = {for (var i = 0; i < ordered.length; i++) ordered[i].id: i};

    // Số cột theo bề ngang lúc chưa mở khung phải → mở/đóng chỉ thu/phóng ô đều,
    // không đổi cột nên không có cảnh phóng to rồi thu nhỏ.
    final settled = MasterDetailScope.maybeOf(context)?.fullWidth;
    return LayoutBuilder(builder: (context, c) {
      final cols = ((settled ?? c.maxWidth) / 120).floor().clamp(3, 10);
      return CustomScrollView(
        primary: false,
        slivers: [
          for (final g in groups) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: GroupHeader(g.label, trailing: '{0} ảnh'.trf([g.photos.length])),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 4,
                  mainAxisSpacing: 4,
                ),
                itemCount: g.photos.length,
                itemBuilder: (context, i) => _PhotoTile(
                  photo: g.photos[i],
                  ordered: ordered,
                  index: indexOf[g.photos[i].id] ?? 0,
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(
              child: SizedBox(height: 8 + MediaQuery.paddingOf(context).bottom)),
        ],
      );
    });
  }
}

class _PhotoTile extends ConsumerWidget {
  const _PhotoTile({
    required this.photo,
    required this.ordered,
    required this.index,
  });

  final Photo photo;
  final List<Photo> ordered;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = DetailRef.photo(photo.id);
    final selected = isDetailSelected(context, ref, detail);
    // Mỗi ô tự vẽ riêng: co giãn lưới chỉ đổi kích thước, không vẽ lại cả lưới.
    return RepaintBoundary(child: Material(
      color: Color(photo.colorValue),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: selected
            ? BorderSide(
                color: Theme.of(context).colorScheme.primary, width: 3)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          final scope = MasterDetailScope.maybeOf(context);
          // Màn rộng: khung chi tiết; hẹp: khung xem ảnh gốc toàn màn hình.
          if (scope != null && scope.split) {
            openDetail(context, ref, detail);
          } else {
            showPhotoViewer(context, ordered, index);
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            PhotoThumb(photo: photo),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.65),
                    ],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 12, 6, 5),
                  child: Text(
                    photo.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ));
  }
}

// ======================================================== Bộ nhớ ảnh

/// Dung lượng ảnh trên máy + xóa ảnh gốc đã lưu trên Drive.
Future<void> showImageCacheSheet(BuildContext context, WidgetRef ref) {
  return showFormSheet<void>(
    context,
    title: 'Bộ nhớ ảnh'.tr,
    builder: (_) => const _CacheSheet(),
  );
}

class _CacheSheet extends ConsumerStatefulWidget {
  const _CacheSheet();

  @override
  ConsumerState<_CacheSheet> createState() => _CacheSheetState();
}

class _CacheSheetState extends ConsumerState<_CacheSheet> {
  late Future<ImageCacheStats> _stats =
      ref.read(imageRepositoryProvider).stats();

  Future<void> _clear() async {
    final messenger = ScaffoldMessenger.of(context);
    final freed = await ref.read(imageRepositoryProvider).clearUploadedFull();
    if (!mounted) return;
    setState(() => _stats = ref.read(imageRepositoryProvider).stats());
    showToast(messenger, 'Đã giải phóng {0}'.trf([ImageCacheStats.size(freed)]));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<ImageCacheStats>(
      future: _stats,
      builder: (context, snap) {
        final s = snap.data;
        if (s == null) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        Widget row(String l, String v) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text(l)),
                  Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            );
        return FormBody(
          saveLabel: 'Xóa ảnh gốc đã lên Drive'.tr,
          onSave: s.uploadedFullBytes > 0 ? _clear : null,
          children: [
            row('Ảnh lưu trên máy'.tr, '{0} ảnh'.trf([s.count])),
            row('Ảnh gốc'.tr, ImageCacheStats.size(s.fullBytes)),
            row('Ảnh nhỏ'.tr, ImageCacheStats.size(s.thumbBytes)),
            row('Tổng dung lượng'.tr, ImageCacheStats.size(s.totalBytes)),
            const Divider(),
            row('Đã lưu trên Drive'.tr, '{0} ảnh'.trf([s.uploadedCount])),
            row('Có thể giải phóng'.tr,
                ImageCacheStats.size(s.uploadedFullBytes)),
            const SizedBox(height: 8),
            Text(
              s.uploadedCount == 0
                  ? 'Chưa có ảnh nào đã đẩy lên Drive. Sau khi đồng bộ Drive, có thể xóa ảnh gốc khỏi máy để tiết kiệm bộ nhớ (ảnh nhỏ vẫn giữ, ảnh gốc tải lại từ Drive khi cần).'.tr
                  : 'Chỉ xóa ảnh gốc của các ảnh đã có trên Drive; ảnh nhỏ vẫn giữ lại để xem danh sách.'.tr,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        );
      },
    );
  }
}

