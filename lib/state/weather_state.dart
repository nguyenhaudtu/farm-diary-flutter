import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../data/weather/weather_service.dart';
import 'db_providers.dart';
import 'today_data.dart';
import '../core/i18n/i18n.dart';

class WeatherState {
  const WeatherState({this.snapshot, this.loading = false, this.message = ''});

  final WeatherSnapshot? snapshot;
  final bool loading;
  final String message;

  WeatherState copyWith(
          {WeatherSnapshot? snapshot, bool? loading, String? message}) =>
      WeatherState(
        snapshot: snapshot ?? this.snapshot,
        loading: loading ?? this.loading,
        message: message ?? this.message,
      );
}

/// Client HTTP cho Open-Meteo; test ghi đè bằng client giả.
final weatherClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

/// Thời tiết Open-Meteo theo tọa độ vườn. Chỉ tự tải khi vườn đã khai báo
/// tọa độ (không gửi vị trí mặc định đi đâu). Làm mới khi mở app, khi quay
/// lại app và mỗi 40 phút; cache cục bộ dùng khi mất mạng.
class WeatherController extends Notifier<WeatherState>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _started = false;

  @override
  WeatherState build() {
    ref.onDispose(_stop);
    return const WeatherState();
  }

  WeatherService get _service => WeatherService(
        db: ref.read(appDatabaseProvider),
        client: ref.read(weatherClientProvider),
      );

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      final cached = await _service.cached();
      if (cached != null && _started) state = state.copyWith(snapshot: cached);
      await refresh();
      _timer = Timer.periodic(WeatherService.ttl, (_) => refresh());
    } on Object {
      // Đã gỡ cây widget giữa chừng.
    }
  }

  /// [force] = bấm "Cập nhật" (bỏ qua hạn cache, báo kết quả).
  Future<void> refresh({bool force = false}) async {
    if (state.loading) return;
    final loc = await ref.read(gardenLocationProvider.future);
    if (!_started) return;
    if (!loc.declared) {
      if (force) {
        state = state.copyWith(message: 'Chưa nhập tọa độ vườn (tab Vườn).'.tr);
      }
      return;
    }
    state = state.copyWith(loading: true, message: '');
    final snap = await _service.load(loc.lat, loc.lng, force: force);
    if (!_started) return;
    state = WeatherState(
      snapshot: snap ?? state.snapshot,
      message: snap == null
          ? 'Không tải được thời tiết (kiểm tra mạng).'.tr
          : 'Cập nhật {0}'.trf([_hm(snap.fetchedAt)]),
    );
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _started) unawaited(refresh());
  }

  void _stop() {
    _started = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}

final weatherControllerProvider =
    NotifierProvider<WeatherController, WeatherState>(WeatherController.new);
