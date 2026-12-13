import 'package:material_ui/material_ui.dart';

/// Giống IndexedStack (giữ trạng thái mọi tab con đã mở, dựng lười),
/// thêm hiệu ứng: nội dung mới trượt vào theo hướng bấm (trái → từ trái,
/// phải → từ phải) — thanh tab đứng yên, giống bản PWA 294.
///
/// Cấu trúc widget của mỗi ô cố định (Offstage → TickerMode → Fade → Slide)
/// nên không bao giờ mất State khi đổi tab.
class AnimatedIndexedStack extends StatefulWidget {
  const AnimatedIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 220),
  });

  final int index;
  final List<Widget> children;
  final Duration duration;

  @override
  State<AnimatedIndexedStack> createState() => _AnimatedIndexedStackState();
}

class _AnimatedIndexedStackState extends State<AnimatedIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late Animation<Offset> _slide = _buildSlide(0);
  late final Set<int> _visited = {widget.index};

  Animation<Offset> _buildSlide(int direction) => Tween<Offset>(
        begin: Offset(0.08 * direction, 0),
        end: Offset.zero,
      ).animate(_curve);

  @override
  void didUpdateWidget(covariant AnimatedIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _visited.add(widget.index);
      _slide = _buildSlide(widget.index > oldWidget.index ? 1 : -1);
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          KeyedSubtree(
            key: ValueKey<int>(i),
            child: !_visited.contains(i)
                ? const SizedBox.shrink()
                : _slot(i, widget.children[i]),
          ),
      ],
    );
  }

  Widget _slot(int i, Widget child) {
    final active = i == widget.index;
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: FadeTransition(
          opacity: active ? _curve : kAlwaysCompleteAnimation,
          child: SlideTransition(
            position:
                active ? _slide : const AlwaysStoppedAnimation(Offset.zero),
            child: child,
          ),
        ),
      ),
    );
  }
}
