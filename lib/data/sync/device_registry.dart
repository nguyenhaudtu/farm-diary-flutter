import 'sync_transport.dart';

/// Một máy đã kết nối cùng Google Sheet (Apps Script ≥ 1.16.0 ghi lại mỗi
/// lần máy đồng bộ).
class SyncDevice {
  const SyncDevice({
    required this.id,
    required this.name,
    this.platform = '',
    this.app = '',
    this.firstSeen,
    this.lastSeen,
    this.wipe = false,
    this.wipeAt,
  });

  final String id;
  final String name;
  final String platform;

  /// Phiên bản app trên máy đó.
  final String app;
  final DateTime? firstSeen;
  final DateTime? lastSeen;

  /// Đang chờ xóa dữ liệu (máy sẽ tự xóa ở lần đồng bộ kế tiếp).
  final bool wipe;
  final DateTime? wipeAt;

  static DateTime? _ms(Object? v) {
    final n = v is num ? v : num.tryParse('${v ?? ''}');
    return n == null || n <= 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(n.toInt());
  }

  factory SyncDevice.fromJson(Map<Object?, Object?> j) => SyncDevice(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        platform: '${j['platform'] ?? ''}',
        app: '${j['app'] ?? ''}',
        firstSeen: _ms(j['firstSeen']),
        lastSeen: _ms(j['lastSeen']),
        wipe: j['wipe'] == true,
        wipeAt: _ms(j['wipeAt']),
      );
}

/// Gọi các action quản lý máy của Apps Script.
class DeviceRegistry {
  DeviceRegistry(this.transport);

  final SyncTransport transport;

  /// Bản Apps Script đầu tiên có danh sách máy.
  static const minScript = '1.16.0';

  static List<SyncDevice> _parse(Map<String, Object?> res) => [
        for (final d in (res['devices'] as List?) ?? const [])
          if (d is Map) SyncDevice.fromJson(d),
      ]..sort((a, b) => (b.lastSeen ?? DateTime(2000))
          .compareTo(a.lastSeen ?? DateTime(2000)));

  Future<List<SyncDevice>> list() => _call('listDevices', const {});

  /// Bật / hủy lệnh xóa dữ liệu máy [id].
  Future<List<SyncDevice>> setWipe(String id, {required bool on}) =>
      _call('wipeDevice', {'id': id, 'on': on});

  /// Bỏ máy [id] khỏi danh sách (máy cũ không dùng nữa; nếu máy đó còn đồng
  /// bộ thì sẽ hiện lại).
  Future<List<SyncDevice>> forget(String id) =>
      _call('forgetDevice', {'id': id});

  Future<List<SyncDevice>> _call(String action, Map<String, Object?> body) async {
    try {
      return _parse(await transport.call(action, body));
    } on SyncException catch (e) {
      if (e.message.contains('Action không hợp lệ')) {
        throw SyncException(
            'Apps Script chưa có danh sách máy — dán lại Code.gs bản $minScript rồi triển khai phiên bản mới.');
      }
      rethrow;
    }
  }
}
