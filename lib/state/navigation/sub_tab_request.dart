import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../settings/view_memory.dart';
import 'app_tab.dart';
import 'nav_controller.dart';

/// Yêu cầu đổi tab con của một trang (vd. Hôm nay → Nhật ký › Ca làm).
class SubTabRequest {
  const SubTabRequest(this.tab, this.index, this.seq);

  final AppTab tab;
  final int index;

  /// Tăng dần để cùng một yêu cầu bắn lại vẫn được nhận.
  final int seq;
}

class SubTabRequests extends Notifier<SubTabRequest?> {
  int _seq = 0;

  @override
  SubTabRequest? build() => null;

  void request(AppTab tab, int index) =>
      state = SubTabRequest(tab, index, ++_seq);
}

final subTabRequestProvider =
    NotifierProvider<SubTabRequests, SubTabRequest?>(SubTabRequests.new);

/// Hàm đọc provider (`ref.read` của WidgetRef / ProviderContainer).
typedef ProviderReader = T Function<T>(ProviderListenable<T> provider);

/// Sang [tab] và mở tab con [index]: ghi nhớ để trang chưa dựng mở đúng,
/// trang đã dựng nhận yêu cầu ngay.
void goToSubTab(ProviderReader read, AppTab tab, int index) {
  final key = switch (tab) {
    AppTab.inventory => ViewMemory.stockKind,
    AppTab.stats => ViewMemory.statsTab,
    AppTab.diary => ViewMemory.diaryMode,
    AppTab.today => null,
  };
  if (key != null) read(viewMemoryProvider).setIndex(key, index);
  read(subTabRequestProvider.notifier).request(tab, index);
  read(navControllerProvider).goTo(tab);
}
