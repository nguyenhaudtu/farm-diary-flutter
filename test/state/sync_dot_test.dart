import 'package:farm_diary/state/sync_state.dart';
import 'package:farm_diary/ui/widgets/sync_dot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = DateTime(2026, 12, 7, 10);

  test('chấm trạng thái: xám / đỏ / vàng / xanh', () {
    expect(syncLightOf(const SyncStatus()), SyncLight.notConnected);
    // Đã kết nối nhưng chưa đồng bộ lần nào.
    expect(syncLightOf(const SyncStatus(configured: true)), SyncLight.notSynced);
    // Đang chạy → vàng (kể cả khi còn hàng đợi).
    expect(
        syncLightOf(const SyncStatus(configured: true, running: true, pending: 3)),
        SyncLight.syncing);
    // Xong, không còn gì chờ đẩy → xanh.
    expect(syncLightOf(SyncStatus(configured: true, lastAt: t)), SyncLight.synced);
    // Còn bản ghi chờ đẩy hoặc lần gần nhất lỗi → đỏ.
    expect(syncLightOf(SyncStatus(configured: true, lastAt: t, pending: 2)),
        SyncLight.notSynced);
    expect(syncLightOf(SyncStatus(configured: true, lastAt: t, lastOk: false)),
        SyncLight.notSynced);
  });
}
