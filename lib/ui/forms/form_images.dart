import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/i18n.dart';
import '../../data/repositories/image_repository.dart';
import '../../domain/models/item_image.dart';
import '../../state/db_providers.dart';
import '../../state/image_tags.dart';
import '../details/item_images.dart';

/// Ảnh chọn ngay trong form (thêm/sửa ca, thêm phân thuốc/vật tư): 2 nút
/// "Chọn ảnh" / "Chụp ảnh" + dải ảnh nhỏ (chạm đổi nhãn, X để bỏ).
///
/// Form giữ trạng thái qua [FormImagesState]: ảnh có sẵn ([kept], khi sửa ca)
/// và ảnh mới ([pending], đã nén + lưu trên máy). Gọi [FormImagesState.build]
/// khi lưu và [FormImagesState.discardUnsaved] khi hủy form.
class FormImagesState {
  FormImagesState({List<ItemImage> existing = const []})
      : kept = [...existing],
        _existing = [...existing];

  final List<ItemImage> _existing;
  final List<ItemImage> kept;
  final List<PendingImage> pending = [];
  bool _saved = false;

  bool get changed =>
      pending.isNotEmpty || kept.length != _existing.length;

  /// Danh sách ảnh để lưu (ảnh cũ còn giữ + ảnh mới đặt tên theo [baseName]).
  List<ItemImage> build(String baseName, DateTime date) {
    _saved = true;
    final names = suggestNames(
        baseName, date, pending, kept.map((e) => e.name));
    final ts = DateTime.now().millisecondsSinceEpoch;
    return [
      ...kept,
      for (var i = 0; i < pending.length; i++)
        ItemImage(
          id: pending[i].blobId,
          name: names[i],
          tag: pending[i].tag,
          shotDate: date,
          local: pending[i].blobId,
          // Giờ thêm ảnh: Thư viện xếp ảnh cùng ngày theo thứ tự này.
          extra: {'ts': ts + i},
        ),
    ];
  }

  /// Hủy form: xóa dữ liệu các ảnh mới chưa gắn vào bản ghi nào.
  Future<void> discardUnsaved(ImageRepository repo) async {
    if (_saved) return;
    await repo.discard(pending.map((p) => p.blobId));
  }
}

class FormImages extends ConsumerWidget {
  const FormImages({
    super.key,
    required this.state,
    required this.onChanged,
    this.tagAt = defaultTagAt,
  });

  final FormImagesState state;
  final VoidCallback onChanged;

  /// Nhãn gợi ý theo thứ tự ảnh.
  final ImageTag Function(int index) tagAt;

  Future<void> _pick(
      BuildContext context, WidgetRef ref, ImageSource source) async {
    final got = await pickPendingImages(context, ref, source,
        startIndex: state.kept.length + state.pending.length, tagAt: tagAt);
    if (got.isEmpty) return;
    state.pending.addAll(got);
    onChanged();
  }

  Future<void> _retag(
      BuildContext context, WidgetRef ref, PendingImage p, Offset at) async {
    final tags = ref.read(imageTagsProvider).value ?? ImageTag.values;
    final t = await showMenu<ImageTag>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        for (final t in tags)
          CheckedPopupMenuItem(
              value: t, checked: p.tag == t, child: Text(t.label)),
      ],
    );
    if (t == null) return;
    p.tag = t;
    onChanged();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canCamera =
        ImagePicker().supportsImageSource(ImageSource.camera);
    final count = state.kept.length + state.pending.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('form-img-gallery'),
                onPressed: () => _pick(context, ref, ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(count == 0 ? 'Thêm ảnh'.tr : 'Thêm ảnh ({0})'.trf([count]),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (canCamera) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('form-img-camera'),
                  onPressed: () => _pick(context, ref, ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: Text('Chụp ảnh'.tr,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ],
        ),
        if (count > 0) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 80,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final k in state.kept)
                  _Thumb(
                    key: ValueKey('kept-${k.id}'),
                    label: k.tag.label,
                    child: k.local == null
                        ? null
                        : _BlobThumb(blobId: k.local!),
                    onRemove: () {
                      state.kept.remove(k);
                      onChanged();
                    },
                  ),
                for (final p in state.pending)
                  Builder(
                    builder: (ctx) => _Thumb(
                      key: ValueKey('new-${p.blobId}'),
                      label: p.tag.label,
                      onTapAt: (pos) => _retag(ctx, ref, p, pos),
                      onRemove: () {
                        state.pending.remove(p);
                        ref.read(imageRepositoryProvider).discard([p.blobId]);
                        onChanged();
                      },
                      child: Image.memory(p.thumb,
                          fit: BoxFit.cover, gaplessPlayback: true),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BlobThumb extends ConsumerWidget {
  const _BlobThumb({required this.blobId});
  final String blobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(imageThumbProvider(blobId)).value;
    if (bytes == null) return const SizedBox.shrink();
    return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    super.key,
    required this.label,
    required this.onRemove,
    this.onTapAt,
    this.child,
  });

  final String label;
  final VoidCallback onRemove;
  final ValueChanged<Offset>? onTapAt;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTapUp: onTapAt == null ? null : (d) => onTapAt!(d.globalPosition),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child ??
                    ColoredBox(
                      color: scheme.surfaceContainerHighest,
                      child: Icon(Icons.image_outlined, color: scheme.outline),
                    ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    color: Colors.black54,
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onRemove,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: Tooltip(
                          message: 'Bỏ ảnh'.tr,
                          child: const Icon(Icons.close_rounded,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
