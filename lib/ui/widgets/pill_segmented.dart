import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'glass.dart';

/// Thanh chọn dạng viên thuốc (cao 46px) với viên nền trượt mượt.
/// Dùng cho tab con: Tuần/Tháng/Ca làm, Phân thuốc/Vật tư, Công/Chi phí/…
class PillSegmented extends StatelessWidget {
  const PillSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.icons,
    this.onReselect,
    this.blur = true,
  });

  final List<String> labels;
  final List<IconData>? icons;
  final int index;
  final ValueChanged<int> onChanged;

  /// Bấm lại ô đang chọn (vd. Tuần / Tháng: mở chọn ngày đầu).
  final ValueChanged<int>? onReselect;

  /// Đặt false khi nằm trong nội dung trang (không đè lên gì).
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = labels.length;
    return GlassPill(
      blur: blur,
      child: Container(
      height: AppTheme.pillHeight,
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(n == 1 ? 0.0 : -1 + 2 * index / (n - 1), 0),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppTheme.pillHeight / 2),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(AppTheme.pillHeight / 2),
                      onTap: i == index
                          ? (onReselect == null ? null : () => onReselect!(i))
                          : () => onChanged(i),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (icons != null) ...[
                              Icon(
                                icons![i],
                                size: 18,
                                color: i == index
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 180),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: i == index
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: i == index
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                                child: Text(
                                  labels[i],
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}
