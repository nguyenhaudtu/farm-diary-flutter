import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_tab.dart';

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
