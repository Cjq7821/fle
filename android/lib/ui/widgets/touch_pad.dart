import 'package:material_ui/material_ui.dart';

/// 下部：正方形触摸区（边长 = 屏幕宽）。
///
/// 显示层轨迹使用 Flutter PointerEvent（本地坐标），
/// 参数估计使用原生 MotionEvent 通道数据——
/// 两套坐标天然可交叉验证。
class TouchPad extends StatefulWidget {
  const TouchPad({super.key, required this.side});

  /// 边长（逻辑像素），等于屏幕宽
  final double side;

  @override
  State<TouchPad> createState() => _TouchPadState();
}

class _TouchPadState extends State<TouchPad> {
  final List<Offset> _trail = <Offset>[];
  Offset? _active;

  void _update(PointerEvent e) {
    setState(() {
      if (e is PointerUpEvent || e is PointerCancelEvent) {
        _active = null;
        return;
      }
      if (e is PointerDownEvent) _trail.clear();
      _active = e.localPosition;
      _trail.add(e.localPosition);
      if (_trail.length > 512) _trail.removeAt(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      height: widget.side,
      child: Listener(
        onPointerDown: _update,
        onPointerMove: _update,
        onPointerUp: _update,
        onPointerCancel: _update,
        child: Container(
          decoration: BoxDecoration(
            color: cs.primaryContainer.withValues(alpha: 0.3),
            border: Border(
              top: BorderSide(color: cs.outlineVariant),
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: TouchPadPainter(active: _active, trail: _trail),
                ),
              ),
              if (_active == null)
                Center(
                  child: Text(
                    '请在此触摸、滑动',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: cs.onPrimaryContainer.withValues(alpha: 0.7),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class TouchPadPainter extends CustomPainter {
  TouchPadPainter({required this.active, required this.trail});

  final Offset? active;
  final List<Offset> trail;

  @override
  void paint(Canvas canvas, Size size) {
    if (trail.length > 1) {
      final paint = Paint()
        ..color = Colors.green.withValues(alpha: 0.25)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (int i = 1; i < trail.length; i++) {
        canvas.drawLine(trail[i - 1], trail[i], paint);
      }
    }
    final a = active;
    if (a != null) {
      canvas.drawCircle(
        a,
        14,
        Paint()..color = Colors.green.withValues(alpha: 0.3),
      );
      canvas.drawCircle(a, 4, Paint()..color = Colors.green);
    }
  }

  @override
  bool shouldRepaint(TouchPadPainter oldDelegate) => true;
}
