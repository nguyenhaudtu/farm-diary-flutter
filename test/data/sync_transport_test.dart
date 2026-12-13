import 'dart:convert';

import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('POST text/plain, gặp 302 thì GET theo location', () async {
    final seen = <String>[];
    final client = MockClient((req) async {
      seen.add('${req.method} ${req.url}');
      if (req.method == 'POST') {
        expect(req.headers['content-type'], startsWith('text/plain'));
        final body = jsonDecode(req.body) as Map;
        expect(body['key'], 'k1');
        expect(body['action'], 'ping');
        return http.Response('', 302,
            headers: {'location': 'https://result.example/echo?x=1'});
      }
      return http.Response(jsonEncode({'ok': true, 'data': {'pong': 1}}), 200);
    });
    final t = HttpSyncTransport(
        url: 'https://script.example/exec', key: 'k1', client: client);
    final r = await t.call('ping');
    expect(r['pong'], 1);
    expect(seen, [
      'POST https://script.example/exec',
      'GET https://result.example/echo?x=1',
    ]);
  });

  test('lỗi: ok=false, không phải JSON, mã HTTP, URL sai', () async {
    HttpSyncTransport make(http.Response r) => HttpSyncTransport(
        url: 'https://s.example/exec',
        key: 'k',
        client: MockClient((_) async => r));
    await expectLater(
        make(http.Response(jsonEncode({'ok': false, 'error': 'Sai mã khóa'}), 200,
                headers: {'content-type': 'application/json; charset=utf-8'}))
            .call('ping'),
        throwsA(isA<SyncException>()
            .having((e) => e.message, 'message', 'Sai mã khóa')));
    await expectLater(make(http.Response('<html>', 200)).call('ping'),
        throwsA(isA<SyncException>()));
    await expectLater(make(http.Response('x', 500)).call('ping'),
        throwsA(isA<SyncException>()));
    await expectLater(
        HttpSyncTransport(url: 'abc', key: 'k').call('ping'),
        throwsA(isA<SyncException>()));
  });

  test('mất mạng → offline', () async {
    final t = HttpSyncTransport(
        url: 'https://s.example/exec',
        key: 'k',
        client: MockClient((_) async => throw http.ClientException('down')));
    await expectLater(t.call('ping'),
        throwsA(isA<SyncException>().having((e) => e.offline, 'offline', true)));
  });
}