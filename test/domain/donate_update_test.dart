import 'package:farm_diary/data/system/ota_service.dart';
import 'package:farm_diary/domain/services/donate_rules.dart';
import 'package:farm_diary/state/settings/app_settings.dart';
import 'package:farm_diary/ui/shell/donate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Fixed implements UpdateSource {
  _Fixed(this.info, {this.fail = false});
  final AppUpdateInfo? info;
  final bool fail;

  @override
  Future<AppUpdateInfo?> check(int currentBuild) async {
    if (fail) throw Exception('mất mạng');
    return info;
  }
}

AppUpdateInfo _info(int build) =>
    AppUpdateInfo(version: '2.$build', build: build, apk: 'x$build');

void main() {
  group('DonateRules', () {
    final now = DateTime(2026, 12, 13, 7);
    test('mỗi ngày nhắc 1 lần, đã ủng hộ thì thôi', () {
      expect(DonateRules.due(done: false, shownDay: null, now: now), isTrue);
      expect(
          DonateRules.due(done: false, shownDay: '2026-12-13', now: now),
          isFalse);
      expect(
          DonateRules.due(done: false, shownDay: '2026-12-12', now: now),
          isTrue);
      expect(DonateRules.due(done: true, shownDay: null, now: now), isFalse);
    });

    test('đọc donate.json', () {
      final i = DonateInfo.parse(
          '{"bank":"Techcombank","holder":"A","account":"","qr":"assets/q.jpg"}');
      expect(i.bank, 'Techcombank');
      expect(i.account, isEmpty);
      expect(i.hasQr, isTrue);
      expect(DonateInfo.parse('rác').hasQr, isFalse);
    });
  });

  group('GitHubReleaseChecker', () {
    test('lấy build từ tên file APK đính kèm', () {
      final i = GitHubReleaseChecker.parse('''
{"tag_name":"v2.21.0","body":"- Mới","assets":[
 {"name":"farmdiary-66.apk.sha256","browser_download_url":"https://x/s"},
 {"name":"farmdiary-66.apk","size":85486289,"browser_download_url":"https://x/a.apk"}]}''');
      expect(i!.build, 66);
      expect(i.version, '2.21.0');
      expect(i.apk, 'https://x/a.apk');
      expect(i.notes, '- Mới');
      expect(i.sizeBytes, 85486289);
    });

    test('không có APK hợp lệ → null', () {
      expect(GitHubReleaseChecker.parse('{"tag_name":"v1","assets":[]}'),
          isNull);
      expect(GitHubReleaseChecker.parse('không phải json'), isNull);
    });
  });

  group('MultiUpdateSource', () {
    test('chọn bản mới nhất, bỏ qua nguồn lỗi', () async {
      final s = MultiUpdateSource(
          [_Fixed(_info(66)), _Fixed(null, fail: true), _Fixed(_info(67))]);
      expect((await s.check(65))!.build, 67);
    });

    test('mọi nguồn lỗi → ném lỗi', () async {
      final s = MultiUpdateSource([_Fixed(null, fail: true)]);
      expect(() => s.check(65), throwsException);
    });
  });

  testWidgets('Bảng ủng hộ: Tôi đã ủng hộ → không nhắc nữa', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        donateInfoProvider.overrideWith((ref) async =>
            const DonateInfo(bank: 'Techcombank', holder: 'A')),
      ],
      child: const MaterialApp(home: Scaffold(body: DonateSheet())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Techcombank · A'), findsOneWidget);
    await tester.tap(find.text('Tôi đã ủng hộ'));
    await tester.pumpAndSettle();
    expect(prefs.getBool(DonateRules.kDone), isTrue);
  });
}
