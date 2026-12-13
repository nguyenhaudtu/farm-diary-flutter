import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:farm_diary/data/system/ota_service.dart';
import 'package:farm_diary/domain/services/changelog.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements SyncTransport {
  _Fake(this.reply);
  final Map<String, Object?> reply;
  String? action;
  @override
  Future<Map<String, Object?>> call(String action, [Map<String, Object?> body = const {}]) async {
    this.action = action;
    return reply;
  }
}

const _log = '''
## 2.3.0 (6)
- Việc B
- Việc C

## 2.2.0 (5)
- Việc A
''';

void main() {
  test('đọc changelog, lọc theo build', () {
    final all = Changelog.parse(_log);
    expect(all.map((e) => e.build), [6, 5]);
    expect(all.first.version, '2.3.0');
    expect(all.first.lines, ['Việc B', 'Việc C']);
    expect(Changelog.between(all, 5, 6).single.build, 6);
    expect(Changelog.between(all, 0, 6).length, 2);
    expect(Changelog.between(all, 6, 6), isEmpty);
  });

  test('nguồn Drive: có bản mới kèm ghi chú; đã mới nhất thì null', () async {
    final t = _Fake({
      'build': 6,
      'apk': 'https://drive.usercontent.google.com/download?id=ABC&export=download&confirm=t',
      'changelog': _log,
    });
    final c = DriveUpdateChecker(t);
    final i = await c.check(5);
    expect(t.action, 'appUpdate');
    expect(i!.build, 6);
    expect(i.version, '2.3.0');
    expect(i.apk, contains('id=ABC'));
    expect(i.notes, contains('Việc B'));
    expect(i.notes, isNot(contains('Việc A')));
    expect(await c.check(6), isNull);
    expect(await DriveUpdateChecker(_Fake({'build': 0})).check(1), isNull);
  });
}