import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/sync/sync_transport.dart';
import '../../state/day_reminder_scheduler.dart';
import '../../state/db_providers.dart';
import '../../state/settings/app_settings.dart' show sharedPreferencesProvider;
import '../../state/sync_state.dart';
import '../pages/settings/connect_sections.dart' show BackupSection;
import '../../core/i18n/i18n.dart';
import '../widgets/language_picker.dart';
import '../widgets/app_popups.dart';
import '../widgets/app_backdrop.dart';

/// Khóa (chỉ lưu trên máy) đã xem hướng dẫn lần đầu.
const kOnboardedKey = 'sys.onboarded';

/// Tự mở hướng dẫn ở lần chạy đầu (test ghi đè thành false).
final onboardingAutoProvider = Provider<bool>((ref) => true);

const _scriptUrl = 'https://script.google.com/home/projects/create';

/// Bao quanh khung app: lần chạy đầu tiên mở màn hướng dẫn.
class OnboardingHost extends ConsumerStatefulWidget {
  const OnboardingHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OnboardingHost> createState() => _OnboardingHostState();
}

class _OnboardingHostState extends ConsumerState<OnboardingHost> {
  @override
  void initState() {
    super.initState();
    final done =
        ref.read(sharedPreferencesProvider).getBool(kOnboardedKey) ?? false;
    if (ref.read(onboardingAutoProvider) && !done) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showOnboarding(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showOnboarding(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
          fullscreenDialog: true, builder: (_) => const AppBackdrop(child: OnboardingPage())),
    );

enum _Path { none, local, sync }

class _Step {
  const _Step(this.icon, this.title, this.body, {this.hideNext = false});

  final IconData icon;
  final String title;
  final Widget Function() body;
  final bool hideNext;
}

/// Hướng dẫn cho người mới: chọn cách dùng, nối Google Sheets từng bước,
/// bật nhắc việc. Chữ lớn, mỗi màn một việc.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  _Path _path = _Path.none;
  int _i = 0;
  final _url = TextEditingController();
  final _key = TextEditingController();
  bool _busy = false;
  bool _connected = false;
  String _msg = '';
  String _notifyMsg = '';
  bool _leaving = false;
  late final SharedPreferences _prefs;

  @override
  void initState() {
    super.initState();
    _prefs = ref.read(sharedPreferencesProvider);
  }

  /// Người dùng điền địa chỉ + mã khóa rồi bấm Tiếp / Bỏ qua mà chưa bấm
  /// "Kết nối và đồng bộ": vẫn lưu cấu hình và đồng bộ, để khỏi phải nhập lại.
  void _autoConnect() {
    if (_connected || _path != _Path.sync) return;
    final cfg = SyncConfig(url: _url.text.trim(), key: _key.text.trim());
    if (!cfg.ready || !cfg.url.startsWith('https://script.google.com')) return;
    final svc = ref.read(syncServiceProvider.notifier);
    _connected = true;
    unawaited(() async {
      await svc.saveConfig(cfg);
      await svc.syncNow();
    }());
  }

  void _close() {
    _autoConnect();
    setState(() => _leaving = true);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => Navigator.of(context).maybePop());
  }

  @override
  void dispose() {
    _prefs.setBool(kOnboardedKey, true);
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  Future<void> _copyCode() async {
    try {
      final code = await rootBundle.loadString('assets/apps_script/Code.gs');
      await Clipboard.setData(ClipboardData(text: code));
      _toast('Đã sao chép mã. Sang bước tiếp theo để dán.'.tr);
    } on Object catch (e) {
      _toast('Không sao chép được: {0}'.trf([e]));
    }
  }

  Future<void> _openScript() async {
    try {
      final ok = await launchUrl(Uri.parse(_scriptUrl),
          mode: LaunchMode.externalApplication);
      if (!ok) _toast('Không mở được trình duyệt. Hãy vào script.google.com.'.tr);
    } on Object {
      _toast('Không mở được trình duyệt. Hãy vào script.google.com.'.tr);
    }
  }

  Future<void> _paste(TextEditingController c) async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text?.trim() ?? '';
    if (t.isEmpty) {
      _toast('Chưa có gì được sao chép.'.tr);
      return;
    }
    setState(() => c.text = t);
  }

  Future<void> _shareHelp() async {
    await SharePlus.instance.share(ShareParams(
      subject: 'Nhờ giúp nối Farm Diary với Google Sheets'.tr,
      text: 'Nhờ bạn giúp mình nối app Farm Diary với Google Sheets (làm một lần, khoảng 5 phút):\n1. Trong app: Cài đặt › Kết nối › Hướng dẫn kết nối, bấm "Sao chép mã".\n2. Mở {0} bằng tài khoản Gmail của mình, dán mã vào, Lưu.\n3. Chạy hàm setup rồi installTriggers, cho phép quyền. Ghi lại Mã khóa ở Nhật ký thực thi.\n4. Triển khai › Ứng dụng web (Thực thi bằng: Tôi, Quyền truy cập: Bất kỳ ai), sao chép URL.\n5. Dán URL và Mã khóa vào app (bước 4 của hướng dẫn).'.trf([_scriptUrl]),
    ));
  }

  Future<void> _connect() async {
    final cfg = SyncConfig(url: _url.text.trim(), key: _key.text.trim());
    if (!cfg.ready) {
      setState(() => _msg = 'Hãy dán đủ địa chỉ và mã khóa.'.tr);
      return;
    }
    if (!cfg.url.startsWith('https://script.google.com')) {
      setState(() => _msg =
          'Địa chỉ phải bắt đầu bằng https://script.google.com và kết thúc bằng /exec.'.tr);
      return;
    }
    setState(() {
      _busy = true;
      _msg = '';
    });
    try {
      await ref.read(syncTransportFactoryProvider)(cfg).call('ping');
      final svc = ref.read(syncServiceProvider.notifier);
      await svc.saveConfig(cfg);
      unawaited(svc.syncNow());
      if (mounted) {
        setState(() {
          _connected = true;
          _msg = 'Kết nối thành công! Dữ liệu đang được đồng bộ.'.tr;
        });
      }
    } on SyncException catch (e) {
      if (mounted) setState(() => _msg = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _notify() async {
    try {
      final ok = await ref.read(notificationPortProvider).requestPermission();
      setState(() => _notifyMsg = ok
          ? 'Đã bật thông báo.'.tr
          : 'Chưa được cấp quyền. Bạn có thể bật sau trong Cài đặt của điện thoại.'.tr);
    } on Object {
      setState(() => _notifyMsg = 'Không bật được thông báo trên máy này.'.tr);
    }
  }

  Future<void> _demo() async {
    await ref.read(demoSeederProvider).run();
    _toast('Đã nạp dữ liệu mẫu. Xóa lại ở Cài đặt › Dữ liệu mẫu.'.tr);
  }

  // ------------------------------------------------------------ Thành phần

  Widget _text(String s, {bool muted = false}) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyLarge!.copyWith(
        fontSize: 17,
        height: 1.45,
        color: muted ? theme.colorScheme.onSurfaceVariant : null);
    final parts = s.split('**');
    return Text.rich(TextSpan(children: [
      for (final (i, p) in parts.indexed)
        TextSpan(
            text: p,
            style: i.isOdd
                ? base.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary)
                : base),
    ]));
  }

  Widget _line(int n, String s) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
              child: Text('$n',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(child: _text(s)),
          ],
        ),
      );

  Widget _big(IconData icon, String label, VoidCallback? onTap,
          {bool filled = true}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: filled
            ? FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                onPressed: onTap,
                icon: Icon(icon),
                label: Text(label))
            : OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                onPressed: onTap,
                icon: Icon(icon),
                label: Text(label)),
      );

  Widget _choice(IconData icon, String title, String sub, VoidCallback onTap) =>
      Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Icon(icon, size: 34, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    _text(sub, muted: true),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ),
      );

  void _go(int i) => setState(() => _i = i);

  List<_Step> _steps() => [
        _Step(Icons.eco_outlined, 'Chào mừng đến với Farm Diary'.tr, () => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _text('Sổ nhật ký điện tử cho vườn của bạn: ghi **ca làm**, **phân thuốc**, **chi phí**, **công thợ** — kể cả khi không có mạng.'.tr),
                const SizedBox(height: 12),
                _text('Dùng được ngay, không cần tạo tài khoản. Có thể nối với Google Sheets để lưu dự phòng và dùng trên nhiều máy.'.tr),
                const SizedBox(height: 20),
                const LanguagePicker(),
              ],
            )),
        _Step(Icons.alt_route_rounded, 'Bạn muốn dùng thế nào?'.tr, hideNext: true,
            () => Column(children: [
                  _choice(Icons.smartphone_rounded, 'Dùng riêng trên máy này'.tr,
                      'Đơn giản nhất. Dữ liệu lưu ngay trên điện thoại.'.tr, () {
                    _path = _Path.local;
                    _go(2);
                  }),
                  _choice(Icons.cloud_sync_outlined, 'Kết nối Google Sheets'.tr,
                      'Lưu dự phòng, dùng nhiều máy. Cần Gmail, làm một lần khoảng 5 phút.'.tr,
                      () {
                    _path = _Path.sync;
                    _go(2);
                  }),
                  _choice(Icons.restore_rounded, 'Khôi phục từ file sao lưu'.tr,
                      'Dành cho người đã dùng app trước đó.'.tr, () {
                    showAppDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text('Khôi phục dữ liệu'.tr),
                        content: const SingleChildScrollView(
                            child: BackupSection()),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: Text('Đóng'.tr)),
                        ],
                      ),
                    );
                  }),
                ])),
        if (_path == _Path.sync) ...[
          _Step(Icons.checklist_rounded, 'Chuẩn bị'.tr, () => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _text('Bạn cần: **tài khoản Google (Gmail)**, có mạng, và khoảng **5 phút**. Chỉ làm **một lần**.'.tr),
                  const SizedBox(height: 12),
                  _text('Nếu thấy khó, hãy nhờ người thân rành công nghệ làm giúp:'.tr,
                      muted: true),
                  const SizedBox(height: 12),
                  _big(Icons.share_outlined, 'Gửi hướng dẫn cho người giúp'.tr,
                      _shareHelp,
                      filled: false),
                ],
              )),
          _Step(Icons.content_copy_rounded, 'Bước 1/4 · Tạo dự án'.tr, () => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _line(1, 'Bấm nút **Sao chép mã** bên dưới.'.tr),
                  _big(Icons.content_copy_rounded, 'Sao chép mã'.tr, _copyCode),
                  _line(2, 'Bấm **Mở Google Apps Script**, đăng nhập Gmail.'.tr),
                  _big(Icons.open_in_new_rounded, 'Mở Google Apps Script'.tr,
                      _openScript,
                      filled: false),
                  _line(3,
                      'Trong trang mở ra: **xóa hết chữ cũ**, chạm giữ vào ô soạn thảo và chọn **Dán**. Rồi bấm biểu tượng **Lưu** (hình đĩa mềm).'.tr),
                ],
              )),
          _Step(Icons.play_circle_outline_rounded, 'Bước 2/4 · Chạy cài đặt'.tr,
              () => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _line(1, 'Ở thanh trên, chọn hàm **setup**, bấm **Chạy**.'.tr),
                      _line(2,
                          'Google hỏi quyền: **Xem lại quyền** → chọn tài khoản → **Nâng cao** → **Đi tới (không an toàn)** → **Cho phép**. Đây là mã của chính bạn nên an toàn.'.tr),
                      _line(3,
                          'Khi hiện **SETUP XONG** ở Nhật ký thực thi, tìm dòng **Mã khóa (nhập vào app)**, chạm giữ để **sao chép** mã khóa và ghi lại.'.tr),
                      _line(4,
                          'Chọn hàm **installTriggers**, bấm **Chạy** (để thời tiết tự cập nhật mỗi sáng).'.tr),
                    ],
                  )),
          _Step(Icons.rocket_launch_outlined, 'Bước 3/4 · Phát hành'.tr, () => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _line(1, 'Bấm **Triển khai** → **Tùy chọn triển khai mới**.'.tr),
                  _line(2, 'Bấm biểu tượng bánh răng, chọn loại **Ứng dụng web**.'.tr),
                  _line(3,
                      '**Thực thi bằng:** Tôi. **Ai có quyền truy cập:** Bất kỳ ai.'.tr),
                  _line(4,
                      'Bấm **Triển khai**, rồi **Sao chép** URL ứng dụng web (kết thúc bằng /exec).'.tr),
                ],
              )),
          _Step(Icons.link_rounded, 'Bước 4/4 · Nhập vào app'.tr, () => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _text('Dán **địa chỉ (URL)** vừa sao chép:'.tr),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: 'https://script.google.com/…/exec',
                      suffixIcon: IconButton(
                        tooltip: 'Dán'.tr,
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: () => _paste(_url),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _text('Dán **mã khóa** đã ghi lại ở bước 2:'.tr),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _key,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: 'Mã khóa'.tr,
                      suffixIcon: IconButton(
                        tooltip: 'Dán'.tr,
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: () => _paste(_key),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _big(Icons.cloud_done_outlined, 'Kết nối và đồng bộ'.tr,
                      _busy ? null : _connect),
                  if (_busy) const LinearProgressIndicator(),
                  if (_msg.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_msg,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _connected
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.error)),
                    ),
                ],
              )),
        ],
        _Step(Icons.notifications_active_outlined, 'Nhắc việc hằng ngày'.tr,
            () => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _text('App có thể **nhắc bạn cập nhật ca làm** mỗi ngày. Bấm nút bên dưới và chọn **Cho phép**.'.tr),
                    const SizedBox(height: 14),
                    _big(Icons.notifications_none_rounded, 'Cho phép thông báo'.tr,
                        _notify),
                    if (_notifyMsg.isNotEmpty) _text(_notifyMsg, muted: true),
                  ],
                )),
        _Step(Icons.celebration_outlined, 'Xong rồi!'.tr, () => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _text('Bạn có thể **nạp dữ liệu mẫu** để làm quen (xóa được bất cứ lúc nào), hoặc vào app và bắt đầu ghi nhật ký.'.tr),
                const SizedBox(height: 14),
                _big(Icons.dataset_outlined, 'Nạp dữ liệu mẫu'.tr, _demo,
                    filled: false),
                _text('Xem lại hướng dẫn này ở **Cài đặt › Kết nối**.'.tr,
                    muted: true),
              ],
            )),
      ];

  @override
  Widget build(BuildContext context) {
    final steps = _steps();
    final i = _i.clamp(0, steps.length - 1);
    final step = steps[i];
    final last = i == steps.length - 1;
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: _leaving || i == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(i - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                    child: Row(children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                              minHeight: 6, value: (i + 1) / steps.length),
                        ),
                      ),
                      TextButton(
                        onPressed: _close,
                        child: Text('Bỏ qua'.tr),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                      children: [
                        Icon(step.icon, size: 56, color: scheme.primary),
                        const SizedBox(height: 12),
                        Text(step.title,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 18),
                        step.body(),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Row(children: [
                      if (i > 0)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size(100, 52)),
                          onPressed: () => _go(i - 1),
                          child: Text('Quay lại'.tr),
                        ),
                      const Spacer(),
                      if (!step.hideNext)
                        FilledButton(
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(140, 52),
                              textStyle: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w700)),
                          onPressed: () {
                            _autoConnect();
                            last ? _close() : _go(i + 1);
                          },
                          child: Text(last
                              ? 'Vào app'.tr
                              : (i == 0 ? 'Bắt đầu'.tr : 'Tiếp tục'.tr)),
                        ),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
