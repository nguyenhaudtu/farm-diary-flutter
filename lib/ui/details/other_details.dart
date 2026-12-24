import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/vn_format.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/models/money_entry.dart';
import '../../domain/models/photo.dart';
import '../../domain/models/shift.dart';
import '../widgets/shift_tile.dart';
import '../../domain/services/money_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/money_period.dart';
import '../../state/library_state.dart';
import '../forms/money_forms.dart';
import '../forms/photo_save.dart';
import '../pages/library/photo_info.dart';
import '../pages/library/photo_viewer.dart';
import 'detail_parts.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';

// ------------------------------------------------------------ Người làm
class WorkerDetail extends ConsumerWidget {
  const WorkerDetail({super.key, required this.worker});

  final String worker;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(laborProvider);
    final pays = ref
        .watch(paymentsProvider)
        .where((p) => p.worker == worker)
        .toList();
    final mine = all.where((l) => l.worker == worker).toList();
    if (mine.isEmpty && pays.isEmpty) {
      return DetailMissing('Không còn công nào.'.tr);
    }
    final span = ref.watch(moneySpanProvider);
    final t = LaborLedger.byWorker(
      labor: mine,
      payments: pays,
      span: span,
    ).firstOrNull;
    final entries = t?.labor ?? const <LaborEntry>[];
    final earned = t?.earned ?? 0;
    final paid = t?.paid ?? 0;
    final owed = t?.owed ?? 0;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(worker,
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('{0} công · {1}'.trf([entries.length, span.label]),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        DetailStats([
          ('Công'.tr, VnFormat.moneyCompact(earned), null),
          ('Trả'.tr, VnFormat.moneyCompact(paid), null),
          (
            'Còn'.tr,
            VnFormat.moneyCompact(owed),
            owed > 0 ? context.appColors.moneyOut : context.appColors.moneyIn,
          ),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => showPayForm(context, ref, worker: worker),
          icon: const Icon(Icons.price_check_rounded),
          label: Text('Trả công'.tr),
        ),
        DetailHeader('Các ngày công'.tr),
        if (entries.isEmpty)
          DetailNote('Không có ngày công trong kỳ này.'.tr),
        for (final e in entries)
          DetailRow(
            title: e.work,
            subtitle:
                '${VnFormat.date(e.date)} · ${e.paid ? 'Đã trả' : 'Chưa trả'}',
            trailing: VnFormat.moneyCompact(e.amount),
          ),
        DetailHeader('Các lần thanh toán'.tr),
        if (t == null || t.payments.isEmpty)
          DetailNote('Chưa có lần thanh toán nào trong kỳ.'.tr),
        for (final p in t?.payments ?? const <PaymentEntry>[])
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => showPayForm(context, ref, payment: p),
            child: DetailRow(
              title: VnFormat.date(p.date),
              subtitle: [
                '{0} ngày công'.trf([p.laborIds.length]),
                if (p.debt > 0) 'nợ riêng {0}'.trf([VnFormat.moneyCompact(p.debt)]),
                if (p.note.isNotEmpty) p.note,
              ].join(' · '),
              trailing: VnFormat.moneyCompact(p.amount),
              trailingColor: context.appColors.moneyOut,
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ Ảnh
/// Menu giữ lâu trên ảnh: tải về máy.
void _photoMenu(BuildContext context, WidgetRef ref, Photo photo) {
  showAppSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListTile(
        leading: const Icon(Icons.file_download_outlined),
        title: Text('Tải về máy'.tr),
        onTap: () {
          Navigator.pop(ctx);
          savePhotoToDevice(context, ref, photo);
        },
      ),
    ),
  );
}

/// Ảnh ở khung phải: ảnh nhỏ hiện ngay (không giật lúc khung mở), sau đó đổi
/// sang ảnh gốc giải mã ở cỡ vừa phải cho nét; luôn cắt kín ô.
class _PaneImage extends ConsumerStatefulWidget {
  const _PaneImage({required this.photo});

  final Photo photo;

  @override
  ConsumerState<_PaneImage> createState() => _PaneImageState();
}

class _PaneImageState extends ConsumerState<_PaneImage> {
  bool _sharp = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 360), () {
      if (mounted) setState(() => _sharp = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final local = photo.localPath;
    final thumb = PhotoThumb(photo: photo, cacheWidth: 720);
    if (!_sharp || local == null) return thumb;
    final full = ref.watch(imageFullProvider(local)).value;
    if (full == null || full.isEmpty) return thumb;
    // Ảnh nét hiện dần đè lên ảnh nhỏ (khi đã giải mã xong) → không chớp.
    return Stack(
      fit: StackFit.expand,
      children: [
        thumb,
        Image.memory(
          full,
          fit: BoxFit.cover,
          cacheWidth: 1100,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, sync) => AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOut,
            child: child,
          ),
        ),
      ],
    );
  }
}

class PhotoDetail extends ConsumerWidget {
  const PhotoDetail({super.key, required this.photoId});

  final String photoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo =
        ref.watch(photosProvider).where((p) => p.id == photoId).firstOrNull;
    if (photo == null) return DetailMissing('Ảnh này không còn.'.tr);
    final ordered = ref.watch(libraryOrderedProvider);
    final idx = ordered.indexWhere((p) => p.id == photo.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Chạm ảnh = xem lớn; giữ lâu = tùy chọn tải về máy.
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: ColoredBox(
              color: Colors.black,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showPhotoViewer(
                    context, idx < 0 ? [photo] : ordered, idx < 0 ? 0 : idx),
                onLongPress: () => _photoMenu(context, ref, photo),
                // Ảnh nhỏ, cắt kín ô (không dải đen), không nạp lại ảnh gốc → mượt.
                child: SizedBox.expand(child: _PaneImage(photo: photo)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Thông tin ảnh ngay dưới hình: ngày tạo, tồn kho, lịch sử nhập / xuất, phiếu.
        PhotoInfoSheet(photo: photo),
      ],
    );
  }
}

// ------------------------------------------------------------ Ca đang làm / chưa làm
/// Hôm nay › "Xem tất cả": mọi ca đang làm và chưa làm, ở khung bên phải.
class OpenShiftsDetail extends ConsumerWidget {
  const OpenShiftsDetail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final shifts = [
      for (final s in ref.watch(shiftsProvider))
        if (s.status == ShiftStatus.inProgress ||
            s.status == ShiftStatus.planned)
          s,
    ]..sort((a, b) => a.date.compareTo(b.date));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Ca đang làm và chưa làm'.tr,
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('{0} ca'.trf([shifts.length]),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        if (shifts.isEmpty) DetailNote('Không có ca nào đang chờ.'.tr),
        for (final s in shifts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(height: 70, child: ShiftTile(shift: s)),
          ),
      ],
    );
  }
}
