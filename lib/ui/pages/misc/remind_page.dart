import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../state/data_providers.dart';
import '../../forms/shift_actions.dart';
import '../../widgets/common.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_date_picker.dart';
import '../../widgets/glass.dart';

/// Nhắc lại ca (màn rộng): bên trái chọn ca gần đây, bên phải chọn ngày nhắc.
class RemindPage extends ConsumerStatefulWidget {
  const RemindPage({super.key});

  @override
  ConsumerState<RemindPage> createState() => _RemindPageState();
}

class _RemindPageState extends ConsumerState<RemindPage> {
  String? _src;
  late DateTime _date;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _date = DateTime(n.year, n.month, n.day + 1);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final seen = <String>{};
    final shifts = [
      for (final s in ref.watch(shiftsProvider))
        if (seen.add(s.name)) s,
    ].take(40).toList();
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);

    final list = shifts.isEmpty
        ? EmptyHint('Chưa có ca nào.'.tr)
        : ListView.builder(
            primary: false,
            padding: const EdgeInsets.fromLTRB(24, 8, 14, 24),
            itemCount: shifts.length,
            itemBuilder: (context, i) {
              final s = shifts[i];
              return Card(
                margin: const EdgeInsets.only(top: 6),
                color: _src == s.id ? scheme.primaryContainer : null,
                child: ListTile(
                  title: Text(s.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      '${VnFormat.relativeDay(s.date)} · ${s.workType}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  trailing: StatusChip(
                      label: s.status.label, color: s.status.color(context)),
                  onTap: () => setState(() => _src = s.id),
                ),
              );
            },
          );

    final picker = _src == null
        ? EmptyHint('Chọn một ca ở bên trái để hẹn ngày nhắc.'.tr,
            icon: Icons.notifications_none_rounded)
        : Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Chọn ngày nhắc lại'.tr,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 380),
                        child: GlassPanel(
                          radius: 32,
                          lamp: true,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
                            child: AppCalendar(
                              initialDate: _date,
                              firstDate: first,
                              lastDate: first.add(const Duration(days: 365)),
                              onChanged: (d) => _date = d,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          final id =
                              await scheduleRemind(context, ref, _src!, _date);
                          if (!mounted) return;
                          setState(() => _busy = false);
                          if (id != null && context.mounted) {
                            Navigator.of(context).maybePop();
                          }
                        },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text('Hẹn nhắc (7h sáng hôm đó)'.tr),
                ),
              ],
            ),
          );

    final narrow = MediaQuery.sizeOf(context).width < 640;
    return Scaffold(
      appBar: AppBar(
        title: Text('Nhắc lại ca'.tr),
        automaticallyImplyLeading: false,
        leading: narrow && _src != null
            ? IconButton(
                tooltip: 'Chọn ca khác'.tr,
                onPressed: () => setState(() => _src = null),
                icon: const Icon(Icons.arrow_back_rounded),
              )
            : null,
      ),
      body: narrow
          ? (_src == null ? list : picker)
          : Row(
        children: [
          SizedBox(
              width: MediaQuery.sizeOf(context).width >= 1000 ? 400 : 300,
              child: list),
          const VerticalDivider(width: 1),
          Expanded(child: picker),
        ],
      ),
    );
  }
}


