import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/device_registry.dart';
import '../data/sync/sync_engine.dart';
import 'app_lock.dart';
import 'device_identity.dart';
import '../data/system/backup_service.dart';
import 'day_reminder_scheduler.dart' show notificationPortProvider;
import '../data/sync/sync_transport.dart';
import 'db_providers.dart';
import '../core/i18n/i18n.dart';

/// Cấu hình kết nối Apps Script (do chủ vườn tự nhập; lưu cục bộ `sys.*`,
/// không bao giờ nằm trong mã nguồn và không đẩy lên Sheets).
class SyncConfig {
  const SyncConfig({this.url = '', this.key = ''});

  final String url;
  final String key;

  bool get ready => url.trim().isNotEmpty && key.trim().isNotEmpty;
}

/// Trạng thái hiển thị ở Cài đặt → Kết nối.
class SyncStatus {
  const SyncStatus({
    this.running = false,
    this.lastAt,
    this.lastOk = true,
    this.message = '',
    this.pending = 0,
    this.progress,
    this.configured = false,
  });

  final bool running;

  /// Đã nhập địa chỉ Web App + mã khóa (chưa nhập thì chấm trạng thái màu xám).
  final bool configured;
  final DateTime? lastAt;
  final bool lastOk;
  final String message;

  /// Số bản ghi đang chờ đẩy (`outbox`).
  final int pending;

  /// Tiến độ tải ảnh "x / n" (null = không tải).
  final String? progress;

  SyncStatus copyWith({
    bool? running,
    DateTime? lastAt,
    bool? lastOk,
    String? message,
    int? pending,
    bool? configured,
    Object? progress = _keep,
  }) =>
      SyncStatus(
        configured: configured ?? this.configured,
        running: running ?? this.running,
        lastAt: lastAt ?? this.lastAt,
        lastOk: lastOk ?? this.lastOk,
        message: message ?? this.message,
        pending: pending ?? this.pending,
        progress: identical(progress, _keep) ? this.progress : progress as String?,
      );

  static const _keep = Object();
}

/// Tạo kênh gọi Apps Script; test ghi đè để dùng máy chủ giả.
final syncTransportFactoryProvider =
    Provider<SyncTransport Function(SyncConfig)>(
  (ref) => (c) => HttpSyncTransport(
      url: c.url, key: c.key, extra: ref.read(appGateProvider).body),
);

/// Điều phối đồng bộ nền: khi mở app, khi quay lại app, sau khi lưu dữ liệu
/// (debounce) và định kỳ 1 phút. Không chặn giao diện; lỗi mạng im lặng thử
/// lại ở lần sau.
class SyncService extends Notifier<SyncStatus> with WidgetsBindingObserver {
  static const kUrl = 'sys.sync.url';
  static const kKey = 'sys.sync.key';
  static const kLast = 'sys.sync.last';
  static const kReloadFix = 'sys.sync.reloadFix52';
  static const interval = Duration(minutes: 1);
  static const debounce = Duration(seconds: 4);

  Timer? _periodic;
  Timer? _debounce;
  StreamSubscription<Object?>? _outbox;
  Future<SyncReport>? _running;
  bool _started = false;
  bool _cancelImages = false;

  @override
  SyncStatus build() {
    ref.onDispose(_stop);
    return const SyncStatus();
  }

  Future<SyncConfig> config() async {
    final s = ref.read(settingsRepositoryProvider);
    return SyncConfig(
      url: await s.get<String>(kUrl) ?? '',
      key: await s.get<String>(kKey) ?? '',
    );
  }

  Future<void> saveConfig(SyncConfig c) async {
    final s = ref.read(settingsRepositoryProvider);
    await s.set(kUrl, c.url.trim());
    await s.set(kKey, c.key.trim());
    await _restart();
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      await _load();
    } on Object {
      // Đã đóng (gỡ cây widget) giữa chừng.
    }
  }

  Future<void> _load() async {
    final last = await ref.read(settingsRepositoryProvider).get<String>(kLast);
    if (last != null) {
      try {
        final m = jsonDecode(last) as Map<String, Object?>;
        state = state.copyWith(
          lastAt: DateTime.tryParse('${m['at']}'),
          lastOk: m['ok'] != false,
          message: '${m['msg'] ?? ''}',
        );
      } catch (_) {}
    }
    if (!_started) return;
    await _restart();
  }

  Future<void> _restart() async {
    _periodic?.cancel();
    _debounce?.cancel();
    await _outbox?.cancel();
    _outbox = null;
    if (!_started) return;
    final c = await config();
    if (!_started) return;
    state = state.copyWith(configured: c.ready);
    if (!c.ready) {
      state = state.copyWith(pending: 0);
      return;
    }
    final db = ref.read(appDatabaseProvider);
    _outbox = db.select(db.outbox).watch().listen((rows) {
      state = state.copyWith(pending: rows.length);
      if (rows.isNotEmpty) {
        _debounce?.cancel();
        _debounce = Timer(debounce, syncNow);
      }
    });
    _periodic = Timer.periodic(interval, (_) => syncNow());
    unawaited(syncNow());
  }

  DateTime? _lastNavSync;

  /// Đổi trang: đồng bộ ngầm (đẩy thay đổi chưa gửi + kéo thay đổi từ máy khác) để dữ liệu
  /// luôn khớp trước khi xem. Cách nhau tối thiểu 8 giây; không làm gì nếu chưa cấu hình.
  void syncOnNavigate() {
    if (!_started || !state.configured || _running != null) return;
    final now = DateTime.now();
    final last = _lastNavSync;
    if (last != null && now.difference(last) < const Duration(seconds: 8)) return;
    _lastNavSync = now;
    unawaited(syncNow());
  }

  /// Đồng bộ ngay (gộp nếu đang chạy). [reload] = tải lại toàn bộ từ đầu.
  Future<SyncReport> syncNow({bool reload = false}) {
    final running = _running;
    if (running != null) return running;
    return _running = _sync(reload).whenComplete(() => _running = null);
  }

  Future<SyncReport> _sync(bool reload) async {
    final c = await config();
    if (!c.ready) {
      return SyncReport(error: 'Chưa nhập địa chỉ Web App và mã khóa.'.tr);
    }
    state = state.copyWith(running: true);
    final me = await DeviceIdentity.load(ref.read(settingsRepositoryProvider));
    final engine = SyncEngine(
      db: ref.read(appDatabaseProvider),
      transport: ref.read(syncTransportFactoryProvider)(c),
      device: me.toJson(),
    );
    try {
      // Bản 2.13.2 sửa lỗi không nhận được bản sửa ca từ máy khác: tải lại
      // toàn bộ một lần để máy nhận đủ các thay đổi trước đây bị bỏ sót.
      final settings = ref.read(settingsRepositoryProvider);
      final firstAfterFix = await settings.get<bool>(kReloadFix) != true;
      if (reload || firstAfterFix) await engine.resetCursor();
      final mode = await ref.read(settingsRepositoryProvider).get<String>('app.imageMode');
      // Web: không tự tải ảnh gốc mỗi lần đồng bộ — giải mã base64 + ghi vào
      // SQLite của trình duyệt (nạp cả tệp vào bộ nhớ) làm app giật và mở chậm.
      // Muốn có ảnh thì tải tay ở Cài đặt › Hình ảnh.
      final r = await engine.sync(
          autoDownload: kIsWeb || mode == 'online' ? 0 : 20);
      if (r.minBuild case final min?) {
        ref.read(appLockProvider.notifier).requireByServer(min);
      } else if (r.ok) {
        ref.read(appLockProvider.notifier).requireByServer(0);
      }
      if (r.wipeRequested) {
        // Chủ vườn ra lệnh xóa máy này từ máy khác: thay đổi chưa đồng bộ đã
        // được đẩy lên Sheet ở trên; xóa sạch sau khi lần đồng bộ này kết thúc.
        state = state.copyWith(running: false);
        unawaited(Future<void>(() => disconnectAndWipe(remote: true)));
        return r;
      }
      if (firstAfterFix && r.ok) await settings.set(kReloadFix, true);
      final now = DateTime.now();
      // Lỗi mạng: giữ thông báo lần thành công gần nhất, thử lại sau.
      if (!(r.offline)) {
        await ref.read(settingsRepositoryProvider).set(
              kLast,
              jsonEncode({'at': now.toIso8601String(), 'ok': r.clean, 'msg': r.summary}),
            );
      }
      state = state.copyWith(
        running: false,
        lastAt: r.offline ? null : now,
        // Còn dòng lỗi → chấm đỏ kèm lý do, không báo "đã đồng bộ" giả.
        lastOk: r.clean,
        message: r.offline ? 'Không có mạng — sẽ thử lại sau.'.tr : r.summary,
      );
      return r;
    } catch (e) {
      state = state.copyWith(running: false, lastOk: false, message: '$e');
      return SyncReport(error: '$e');
    }
  }

  /// Ngắt kết nối máy này khỏi Google Sheets và XÓA SẠCH dữ liệu trên máy
  /// (ca, kho, tiền, ảnh, hàng đợi chưa đẩy, địa chỉ + mã
  /// khóa). Không đụng tới Sheet / Drive và các máy khác; máy này được bỏ
  /// khỏi danh sách máy trên Sheet. [remote] = do lệnh xóa từ máy khác.
  Future<void> disconnectAndWipe({bool remote = false}) async {
    _periodic?.cancel();
    _debounce?.cancel();
    await _outbox?.cancel();
    _outbox = null;
    // Đợi lần đồng bộ đang chạy xong để nó không ghi lại sau khi xóa.
    final running = _running;
    if (running != null) {
      try {
        await running;
      } on Object {
        // Bỏ qua: đằng nào cũng xóa.
      }
    }
    final settings = ref.read(settingsRepositoryProvider);
    try {
      final c = await config();
      final id = await settings.get<String>(DeviceIdentity.kId);
      if (c.ready && id != null) {
        await DeviceRegistry(ref.read(syncTransportFactoryProvider)(c))
            .forget(id)
            .timeout(const Duration(seconds: 20));
      }
    } on Object {
      // Không có mạng / Apps Script cũ: máy vẫn nằm trong danh sách, chủ
      // vườn tự bỏ ở Cài đặt › Kết nối › Các máy đã kết nối.
    }
    try {
      await ref.read(notificationPortProvider).cancelReminder();
    } on Object {
      // Không có quyền thông báo.
    }
    await BackupService(ref.read(appDatabaseProvider)).wipeAll();
    if (remote) {
      await settings.set(kRemoteWiped, DateTime.now().toIso8601String());
    }
    state = state.copyWith(
      running: false,
      configured: false,
      pending: 0,
      lastOk: true,
      message: remote
          ? 'Máy này đã bị xóa dữ liệu theo lệnh từ máy khác.'.tr
          : '',
    );
    await _restart();
  }

  /// Lúc máy này bị xóa từ xa (khóa `ui.*` nên còn sau khi xóa).
  static const kRemoteWiped = 'ui.sync.remoteWipedAt';

  // ------------------------------------------------ Các máy đã kết nối

  Future<DeviceRegistry> _registry() async {
    final c = await config();
    if (!c.ready) {
      throw SyncException('Chưa nhập địa chỉ Web App và mã khóa.'.tr);
    }
    return DeviceRegistry(ref.read(syncTransportFactoryProvider)(c));
  }

  /// Danh tính máy này (id, tên, nền tảng, phiên bản).
  Future<DeviceIdentity> thisDevice() =>
      DeviceIdentity.load(ref.read(settingsRepositoryProvider));

  /// Danh sách máy (đồng bộ trước để máy này có mặt và thông tin mới nhất).
  Future<List<SyncDevice>> devices() async {
    final reg = await _registry();
    await syncNow();
    return reg.list();
  }

  Future<List<SyncDevice>> setDeviceWipe(String id, {required bool on}) async =>
      (await _registry()).setWipe(id, on: on);

  Future<List<SyncDevice>> forgetDevice(String id) async =>
      (await _registry()).forget(id);

  Future<void> renameThisDevice(String name) async {
    await DeviceIdentity.rename(ref.read(settingsRepositoryProvider), name);
    await syncNow();
  }

  /// Kiểm tra đồng bộ: đồng bộ bình thường rồi so TỪNG DÒNG máy này với
  /// Sheet (chỉ đọc). Trả thông báo kết quả và [SyncCheck] (null nếu lỗi).
  Future<(SyncCheck?, String)> check() async {
    final c = await config();
    if (!c.ready) return (null, 'Chưa nhập địa chỉ Web App và mã khóa.'.tr);
    final r = await syncNow();
    if (!r.ok) return (null, r.summary);
    try {
      final engine = SyncEngine(
        db: ref.read(appDatabaseProvider),
        transport: ref.read(syncTransportFactoryProvider)(c),
      );
      final k = await engine.check();
      final lines = [
        if (r.problems.isNotEmpty) r.summary.split('\n').last,
        if (k.ok)
          'Máy này khớp hoàn toàn với Sheet.'.tr
        else ...[
          'Lệch {0} dòng ({1}).'
              .trf([k.diff.length + k.serverOnly.length, k.byTable]),
          'Máy chính: dùng "Ghi đè Sheet bằng máy này". '
                  'Máy phụ: dùng "Tải lại toàn bộ".'
              .tr,
        ],
      ];
      if (!k.ok || r.problems.isNotEmpty) {
        state = state.copyWith(lastOk: false, message: lines.join('\n'));
      }
      return (k, lines.join('\n'));
    } on SyncException catch (e) {
      return (null, e.message);
    } on Object catch (e) {
      return (null, '$e');
    }
  }

  /// Xem trước: so sánh máy này với Sheet (chưa ghi gì lên Sheet).
  Future<(MirrorPlan?, String?)> planMirror() async {
    final c = await config();
    if (!c.ready) return (null, 'Chưa nhập địa chỉ Web App và mã khóa.'.tr);
    try {
      // Máy này là bản gốc: nhắc "ca dự kiến" phải khớp trạng thái ca trên máy.
      await ref.read(shiftRepositoryProvider).reconcilePlans();
      final engine = SyncEngine(
        db: ref.read(appDatabaseProvider),
        transport: ref.read(syncTransportFactoryProvider)(c),
      );
      return (await engine.planMirror(), null);
    } on SyncException catch (e) {
      return (null, e.message);
    } on Object catch (e) {
      return (null, '$e');
    }
  }

  /// Ghi đè Sheet bằng dữ liệu máy này theo [plan]. Trả thông báo kết quả.
  Future<String> applyMirror(MirrorPlan plan) async {
    final c = await config();
    state = state.copyWith(running: true);
    try {
      final engine = SyncEngine(
        db: ref.read(appDatabaseProvider),
        transport: ref.read(syncTransportFactoryProvider)(c),
      );
      final r = await engine.applyMirror(plan);
      state = state.copyWith(
          running: false, lastOk: true, lastAt: DateTime.now(), message: '');
      return 'Đã ghi đè {0} dòng, đánh dấu xóa {1} dòng trên Sheet.'
          .trf([r.$1, r.$2]);
    } on SyncException catch (e) {
      state = state.copyWith(running: false, lastOk: false, message: e.message);
      return e.message;
    } on Object catch (e) {
      state = state.copyWith(running: false, lastOk: false, message: '$e');
      return '$e';
    }
  }

  /// Tải ảnh từ Drive về máy. [from] null = tất cả.
  Future<int> downloadImages({DateTime? from, DateTime? to}) async {
    final c = await config();
    if (!c.ready) return 0;
    _cancelImages = false;
    final engine = SyncEngine(
      db: ref.read(appDatabaseProvider),
      transport: ref.read(syncTransportFactoryProvider)(c),
    );
    try {
      state = state.copyWith(progress: '0');
      final n = await engine.downloadMissingImages(
        from: from,
        to: to,
        isCancelled: () => _cancelImages,
        onProgress: (d, t) => state = state.copyWith(progress: '$d / $t'),
      );
      state = state.copyWith(
          progress: null, message: 'Đã tải {0} ảnh về máy'.trf([n]), lastOk: true);
      return n;
    } on SyncException catch (e) {
      state = state.copyWith(progress: null, message: e.message, lastOk: false);
      return 0;
    }
  }

  void cancelImageDownload() => _cancelImages = true;

  /// Đẩy cài đặt lên Sheet rồi bảo Apps Script tạo / xóa lại sự kiện Calendar
  /// theo kênh nhắc hiện tại. Trả `null` nếu thành công, ngược lại là thông
  /// báo lỗi (chưa kết nối, Apps Script cũ chưa có tùy chọn Calendar, ...).
  Future<String?> resyncCalendar() async {
    final c = await config();
    if (!c.ready) return 'Chưa nhập địa chỉ Web App và mã khóa.'.tr;
    try {
      await syncNow();
      final tr = ref.read(syncTransportFactoryProvider)(c);
      final ping = await tr.call('ping');
      final v = '${ping['version'] ?? ''}';
      if (_versionLess(v, minCalendarScript)) {
        return 'Apps Script đang là bản {0}, cần dán lại Code.gs bản {1} rồi triển khai phiên bản mới.'
            .trf([v.isEmpty ? '?' : v, minCalendarScript]);
      }
      final res = await tr.call('resyncCalendar');
      return res['ok'] == false ? 'Apps Script báo lỗi khi cập nhật lịch.'.tr : null;
    } on SyncException catch (e) {
      return e.message;
    } on Object catch (e) {
      return '$e';
    }
  }

  /// Bản Apps Script đầu tiên có tùy chọn kênh nhắc (`remindChannel`).
  static const minCalendarScript = '1.14.0';

  static bool _versionLess(String a, String b) {
    List<int> p(String s) =>
        s.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final x = p(a), y = p(b);
    for (var i = 0; i < 3; i++) {
      final xi = i < x.length ? x[i] : 0, yi = i < y.length ? y[i] : 0;
      if (xi != yi) return xi < yi;
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _started) unawaited(syncNow());
  }

  void _stop() {
    _started = false;
    _periodic?.cancel();
    _debounce?.cancel();
    _outbox?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}

final syncServiceProvider =
    NotifierProvider<SyncService, SyncStatus>(SyncService.new);
