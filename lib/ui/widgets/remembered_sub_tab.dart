import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation/app_tab.dart';
import '../../state/navigation/back_handlers.dart';
import '../../state/navigation/sub_tab_request.dart';
import '../../state/settings/view_memory.dart';

/// Tab con (Tuần/Tháng/…, Phân thuốc/Vật tư, Công/Chi phí/Thống kê):
/// - mở lại app đúng tab con lần trước ([ViewMemory]);
/// - Back khi đang ở tab con khác tab đầu → về tab con đầu.
mixin RememberedSubTab<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String get subTabKey;
  int get subTabCount;
  AppTab get subTabOwner;

  late int subTab = ref.read(viewMemoryProvider).index(subTabKey, subTabCount);

  VoidCallback? _unregister;

  @override
  void initState() {
    super.initState();
    ref.listenManual(subTabRequestProvider, (prev, next) {
      if (next != null && next.tab == subTabOwner && next.index < subTabCount) {
        setSubTab(next.index);
      }
    });
    _unregister = ref.read(backHandlersProvider).add(
      subTabOwner,
      BackLevel.subTab,
      () {
        if (subTab == 0) return false;
        setSubTab(0);
        return true;
      },
    );
  }

  void setSubTab(int index) {
    if (index == subTab) return;
    setState(() => subTab = index);
    ref.read(viewMemoryProvider).setIndex(subTabKey, index);
  }

  @override
  void dispose() {
    _unregister?.call();
    super.dispose();
  }
}
