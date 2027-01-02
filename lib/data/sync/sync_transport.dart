import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Lỗi đồng bộ có thông điệp hiển thị cho người dùng.
class SyncException implements Exception {
  SyncException(this.message, {this.offline = false});

  final String message;

  /// Lỗi mạng (không tới được máy chủ) — im lặng thử lại sau.
  final bool offline;

  @override
  String toString() => message;
}

/// Apps Script từ chối vì app là bản cũ (Apps Script ≥ 1.19.0).
class OldAppException extends SyncException {
  OldAppException(super.message, this.minBuild);

  /// Số bản thấp nhất được đồng bộ.
  final int minBuild;
}

/// Gọi một action của Apps Script (`Code12.gs`).
abstract class SyncTransport {
  Future<Map<String, Object?>> call(String action, [Map<String, Object?> body]);
}

/// `POST` JSON dạng `text/plain` tới URL Web App. Apps Script trả HTTP 302
/// tới địa chỉ chứa kết quả → tự `GET` theo header `location`.
class HttpSyncTransport implements SyncTransport {
  HttpSyncTransport({
    required this.url,
    required this.key,
    http.Client? client,
    this.extra = const {},
    this.timeout = const Duration(seconds: 150),
  }) : _client = client ?? _shared;

  /// Dùng chung một kết nối: mỗi lần đồng bộ tạo một engine mới, trước đây mở
  /// thêm kết nối mà không đóng.
  static final _shared = http.Client();

  final String url;
  final String key;

  /// Gửi kèm mọi lần gọi (số bản của app).
  final Map<String, Object?> extra;
  final Duration timeout;
  final http.Client _client;

  static const _redirects = {301, 302, 303, 307, 308};

  @override
  Future<Map<String, Object?>> call(String action,
      [Map<String, Object?> body = const {}]) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw SyncException('Địa chỉ Web App chưa đúng.');
    }
    try {
      final req = http.Request('POST', uri)
        // Trình duyệt (bản web) không cho tắt chuyển hướng: để nó tự theo dõi
        // 302 của Apps Script; trên Android/iOS ta tự GET theo `location`.
        ..followRedirects = kIsWeb
        ..headers['Content-Type'] = 'text/plain;charset=utf-8'
        ..body = jsonEncode({'key': key, 'action': action, ...extra, ...body});
      var res = await http.Response.fromStream(
          await _client.send(req).timeout(timeout));
      var hops = 0;
      while (_redirects.contains(res.statusCode) && hops++ < 5) {
        final loc = res.headers['location'];
        if (loc == null) break;
        res = await _client.get(uri.resolve(loc)).timeout(timeout);
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw SyncException('Máy chủ trả mã ${res.statusCode}.');
      }
      return parse(utf8.decode(res.bodyBytes, allowMalformed: true));
    } on SyncException {
      rethrow;
    } on http.ClientException catch (e) {
      throw SyncException('Không kết nối được: ${e.message}', offline: true);
    } on Object catch (e) {
      throw SyncException('Không kết nối được ($e).', offline: true);
    }
  }

  /// Đọc phản hồi JSON; `ok == false` hoặc có `error` → lỗi.
  static Map<String, Object?> parse(String text) {
    Object? v;
    try {
      v = jsonDecode(text);
    } catch (_) {
      throw SyncException(
          'Phản hồi không phải JSON (kiểm tra URL Web App và quyền truy cập).');
    }
    if (v is! Map) throw SyncException('Phản hồi không đúng định dạng.');
    final m = v.cast<String, Object?>();
    if (m['ok'] == false || (m['ok'] == null && m['error'] != null)) {
      final text = '${m['error'] ?? m['message'] ?? 'Máy chủ từ chối.'}';
      if (m['code'] == 'OLD_APP') {
        throw OldAppException(text, (m['minBuild'] as num?)?.toInt() ?? 0);
      }
      throw SyncException(text);
    }
    // Code12.gs trả {ok: true, data: {...}}: chỉ giữ phần data.
    final d = m['data'];
    if (d is Map) return d.cast<String, Object?>();
    if (d != null) return {'data': d};
    return m;
  }
}
