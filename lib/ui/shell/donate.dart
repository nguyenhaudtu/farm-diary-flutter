import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../domain/services/donate_rules.dart';
import '../../state/settings/app_settings.dart' show sharedPreferencesProvider;
import '../forms/form_kit.dart';
import '../forms/photo_save.dart';
import '../widgets/app_popups.dart';

/// Bật nhắc ủng hộ (test tắt để không mở bảng bất ngờ).
final donatePromptEnabledProvider = Provider<bool>((ref) => true);

/// Thông tin ủng hộ đọc từ `assets/donates/donate.json`.
final donateInfoProvider = FutureProvider<DonateInfo>((ref) async {
  try {
    return DonateInfo.parse(
        await rootBundle.loadString('assets/donates/donate.json'));
  } on Object {
    return const DonateInfo();
  }
});

/// Đã bấm "Tôi đã ủng hộ" (lưu cục bộ trên máy).
class DonateDoneNotifier extends Notifier<bool> {
  @override
  bool build() =>
      ref.read(sharedPreferencesProvider).getBool(DonateRules.kDone) ?? false;

  Future<void> set(bool v) async {
    state = v;
    await ref.read(sharedPreferencesProvider).setBool(DonateRules.kDone, v);
  }
}

final donateDoneProvider =
    NotifierProvider<DonateDoneNotifier, bool>(DonateDoneNotifier.new);

/// Bọc khung app: lần mở app đầu tiên mỗi ngày (kể cả quay lại app sang ngày
/// mới) mở bảng ủng hộ, chờ tới khi không còn hộp thoại / bảng nào khác đang mở.
class DonateHost extends ConsumerStatefulWidget {
  const DonateHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DonateHost> createState() => _DonateHostState();
}

class _DonateHostState extends ConsumerState<DonateHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    if (!ref.read(donatePromptEnabledProvider)) return;
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  /// Đợi vài giây sau khi mở (để Có gì mới / Cập nhật hiện trước), rồi thử lại
  /// tối đa 15 lần nếu đang có bảng khác.
  void _schedule([int tries = 0]) {
    _timer?.cancel();
    if (tries > 15) return;
    _timer = Timer(const Duration(seconds: 5), () => _check(tries));
  }

  Future<void> _check(int tries) async {
    if (!mounted || _showing) return;
    final prefs = ref.read(sharedPreferencesProvider);
    final now = DateTime.now();
    if (!DonateRules.due(
      done: ref.read(donateDoneProvider),
      shownDay: prefs.getString(DonateRules.kShownDay),
      now: now,
    )) {
      return;
    }
    // Đang có hộp thoại / form khác phía trên → thử lại sau.
    if (ModalRoute.of(context)?.isCurrent == false) {
      _schedule(tries + 1);
      return;
    }
    _showing = true;
    await prefs.setString(DonateRules.kShownDay, DonateRules.dayKey(now));
    if (mounted) await showDonateSheet(context);
    _showing = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showDonateSheet(BuildContext context) => showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
        child: const DonateSheet(),
      ),
    );

/// Bảng ủng hộ: lời cảm ơn, mã QR, nút Lưu mã QR / Tôi đã ủng hộ / Để sau.
class DonateSheet extends ConsumerWidget {
  const DonateSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final info = ref.watch(donateInfoProvider).value ?? const DonateInfo();
    final done = ref.watch(donateDoneProvider);
    final messenger = ScaffoldMessenger.of(context);

    Future<void> saveQr() async {
      try {
        final data = await rootBundle.load(info.qr);
        await ref.read(photoSinkProvider)(
            'farmdiary-ung-ho.jpg', data.buffer.asUint8List());
      } on Object catch (e) {
        showToast(messenger, 'Không lưu được mã QR: {0}'.trf([e]));
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Ủng hộ Farm Diary'.tr,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            'Farm Diary miễn phí và mã nguồn mở. Nếu app giúp ích cho vườn của bạn, một ly cà phê ủng hộ sẽ giúp tác giả có thêm thời gian sửa lỗi và làm tính năng mới. Cảm ơn bạn!'
                .tr,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (info.hasQr) ...[
            const SizedBox(height: 14),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 260, maxHeight: 420),
                  child: Image.asset(info.qr,
                      fit: BoxFit.contain,
                      errorBuilder: (c, e, s) => const SizedBox.shrink()),
                ),
              ),
            ),
          ],
          if (info.bank.isNotEmpty || info.holder.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              [info.bank, info.holder].where((s) => s.isNotEmpty).join(' · '),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
          if (info.account.isNotEmpty)
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: info.account));
                  showToast(messenger, 'Đã chép số tài khoản.'.tr);
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(info.account),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            'Mở app ngân hàng, chọn Quét mã QR rồi chọn ảnh đã lưu.'.tr,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          if (info.hasQr)
            OutlinedButton.icon(
              onPressed: saveQr,
              icon: const Icon(Icons.download_rounded),
              label: Text('Lưu mã QR'.tr),
            ),
          const SizedBox(height: 8),
          if (done)
            Text('Cảm ơn bạn đã ủng hộ!'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700))
          else
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('Để sau'.tr),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      await ref.read(donateDoneProvider.notifier).set(true);
                      if (context.mounted) Navigator.of(context).pop();
                      showToast(messenger, 'Cảm ơn bạn đã ủng hộ!'.tr);
                    },
                    child: Text('Tôi đã ủng hộ'.tr),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Cài đặt › Ủng hộ: mở lại bảng ủng hộ bất cứ lúc nào.
class DonateSection extends ConsumerWidget {
  const DonateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = ref.watch(donateDoneProvider);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          done
              ? 'Cảm ơn bạn đã ủng hộ! App sẽ không nhắc nữa.'.tr
              : 'App nhắc ủng hộ ở lần mở đầu tiên mỗi ngày, cho tới khi bạn bấm "Tôi đã ủng hộ".'
                  .tr,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => showDonateSheet(context),
            icon: const Icon(Icons.volunteer_activism_outlined),
            label: Text('Xem mã QR ủng hộ'.tr),
          ),
        ),
      ],
    );
  }
}
