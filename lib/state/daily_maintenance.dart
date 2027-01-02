import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/services/shift_rules.dart';
import 'app_lock.dart';
import 'db_providers.dart';
import 'sync_state.dart';
import '../core/i18n/i18n.dart';

/// Chạy chốt cuối ngày (mốc 23h) + hoàn kho ca dự kiến lỡ bị trừ:
/// khi mở app, khi app quay lại từ nền, và hẹn giờ đúng 23:00.
/// Chạy nền, không chặn giao diện; lỗi chỉ ghi log.
class DailyMaintenance with WidgetsBindingObserver {
  DailyMaintenance(this._ref);

  final Ref _ref;
  Timer? _timer;
  Future<void>? _running;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    runNow();
  }

  /// Chạy ngay (gộp nếu đang chạy dở).
  Future<void> runNow() {
    return _running ??= _run().whenComplete(() {
      _running = null;
      _schedule();
    });
  }

  Future<void> _run() async {
    try {
      // Kéo dữ liệu mới từ máy khác trước khi chốt ngày: tránh chốt trên bản cũ
      // rồi ghi đè (thời điểm sửa mới hơn) lên thay đổi vừa có ở máy kia.
      // Đã kết nối Google Sheets mà đồng bộ lỗi / mất mạng: bỏ qua lần này (chạy lại
      // ở lần mở app / 23h sau) thay vì chốt trên dữ liệu cũ.
      final svc = _ref.read(syncServiceProvider.notifier);
      if ((await svc.config()).ready) {
        final r = await svc.syncNow();
        // Còn dòng chưa ghi được xuống máy: chưa đủ dữ liệu để sửa kho.
        if (!r.ok || r.rowsFailed) return;
      }
      // Bản cũ: chỉ xem, không tự sửa gì.
      if (_ref.read(appLockProvider).locked) return;
      final shifts = _ref.read(shiftRepositoryProvider);
      // Khớp nhắc "ca dự kiến" với trạng thái ca trước khi chốt ngày, để máy
      // khác không thấy ca đã làm thành Chưa làm rồi dời sang hôm nay.
      await shifts.reconcilePlans();
      // Không tự dời ca quá hạn nữa (dễ dồn ca giữa các máy): ca lỡ giữ nguyên
      // ngày, hiện nhãn Quá hạn để người dùng tự dời.
      await shifts.repairStock();
    } catch (e, st) {
      debugPrint('DailyMaintenance lỗi: {0}\n{1}'.trf([e, st]));
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!_started) return;
    final now = DateTime.now();
    var next = DateTime(now.year, now.month, now.day, ShiftRules.closingHour);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    _timer = Timer(next.difference(now) + const Duration(seconds: 1), runNow);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) runNow();
  }

  void dispose() {
    _started = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}

final dailyMaintenanceProvider = Provider<DailyMaintenance>((ref) {
  final m = DailyMaintenance(ref);
  ref.onDispose(m.dispose);
  return m;
});
