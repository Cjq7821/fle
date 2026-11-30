import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/finger_estimate.dart';

/// 中部：遮挡估计可视化。
///
/// 触摸点固定锚定在面板中心（"中央固定显示"），
/// 遮挡区域按相对偏移和自动缩放系数绘制，
/// 便于只观察区域形态而不受触摸位置影响。
class OcclusionView extends StatelessWidget {
  const OcclusionView({super.key, required this.estimate});

  final FingerEstimate? estimate;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: OcclusionPainter(estimate: estimate),
            ),
            if (estimate == null ||
                estimate!.sample.radiusMajor == null)
              Center(
                child: Text(
                  '等待触摸…',
                  style: TextStyle(
                    color: Colors.green.withValues(alpha: 0.5),
                    fontSize: 14,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class OcclusionPainter extends CustomPainter {
  OcclusionPainter({required this.estimate});

  final FingerEstimate? estimate;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = Colors.green.withValues(alpha: 0.05);
    canvas.drawRect(Offset.zero & size, bg);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.green.withValues(alpha: 0.4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(20),
      ),
      border,
    );

    final est = estimate;
    if (est == null) return;

    final center = Offset(size.width / 2, size.height / 2);

    // 中心锚点十字（触摸点固定位置）
    final cross = Paint()
      ..strokeWidth = 1
      ..color = Colors.green.withValues(alpha: 0.35);
    canvas.drawLine(center - const Offset(0, 10), center + const Offset(0, 10), cross);
    canvas.drawLine(center - const Offset(10, 0), center + const Offset(10, 0), cross);

    final s = est.sample;

    // 自动缩放：让保守区域适配面板
    double k = 1.0;
    final cons = est.conservativeRegion;
    if (cons != null) {
      final dx = cons.center.dx - s.position.dx;
      final dy = cons.center.dy - s.position.dy;
      final extent =
          math.sqrt(dx * dx + dy * dy) + cons.length / 2 + cons.width / 2;
      final avail = math.min(size.width, size.height) / 2 - 24;
      if (extent > 0 && avail > 0) k = math.min(1.0, avail / extent);
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(k);

    // 接触椭圆（锚定中心）
    final major = s.radiusMajor;
    final minor = s.radiusMinor;
    if (major != null && minor != null) {
      canvas.save();
      if (s.contactOrientation != null) {
        canvas.rotate(s.contactOrientation!);
      }
      final ellipsePaint = Paint()
        ..style = PaintingStyle.fill
        ..color = Colors.green.withValues(alpha: 0.35);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: minor * 2,
          height: major * 2, // orientation=0 假设长轴竖直
        ),
        ellipsePaint,
      );
      canvas.restore();
    }

    // 保守区域（方向未知时的对称区域也画这个）
    if (cons != null) {
      _drawRegion(
        canvas,
        cons,
        s.position,
        fill: Colors.green.withValues(alpha: 0.08),
        stroke: Colors.green.withValues(alpha: 0.45),
        strokeWidth: 1,
      );
    }

    // 最可能区域
    final likely = est.likelyRegion;
    if (likely != null) {
      _drawRegion(
        canvas,
        likely,
        s.position,
        fill: Colors.green.withValues(alpha: 0.25),
        stroke: Colors.green.withValues(alpha: 0.9),
        strokeWidth: 2,
      );
      // 方向箭头：中心 → 区域中心
      final to = likely.center - s.position;
      if (to.distance > 4) {
        final arrow = Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Colors.green.withValues(alpha: 0.8);
        canvas.drawLine(Offset.zero, to * 0.9, arrow);
        final dir = to / to.distance;
        final tip = to * 0.9;
        canvas.drawLine(
            tip, tip - dir * 8 + Offset(-dir.dy, dir.dx) * 4, arrow);
        canvas.drawLine(
            tip, tip - dir * 8 - Offset(-dir.dy, dir.dx) * 4, arrow);
      }
    }

    canvas.restore();
  }

  void _drawRegion(
    Canvas canvas,
    OcclusionRegion region,
    Offset touchPoint, {
    required Color fill,
    required Color stroke,
    required double strokeWidth,
  }) {
    canvas.save();
    final rel = region.center - touchPoint;
    canvas.translate(rel.dx, rel.dy);
    canvas.rotate(region.angleRad);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: region.width,
      height: region.length,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(math.min(region.width, region.length) * 0.3),
    );
    canvas.drawRRect(rrect, Paint()..color = fill);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = stroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(OcclusionPainter oldDelegate) =>
      oldDelegate.estimate != estimate;
}
