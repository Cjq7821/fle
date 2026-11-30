import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../estimator/finger_estimator.dart';

/// 上部：系统反馈参数与估计结果面板
class ParamsPanel extends StatelessWidget {
  const ParamsPanel({
    super.key,
    required this.estimator,
    required this.onCalibrate,
  });

  final FingerEstimator estimator;
  final VoidCallback onCalibrate;

  @override
  Widget build(BuildContext context) {
    final s = estimator.lastSample;
    final est = estimator.currentEstimate;
    final cal = estimator.calibration;
    final progress = estimator.calibrationProgress;
    final cs = Theme.of(context).colorScheme;

    final String pos = s == null
        ? '—'
        : '${s.position.dx.toStringAsFixed(1)}, ${s.position.dy.toStringAsFixed(1)}';
    final String norm = (s?.u == null || s?.v == null)
        ? '—'
        : '${s!.u!.toStringAsFixed(3)}, ${s.v!.toStringAsFixed(3)}';
    final String ellipse = (s?.rawMajor == null || s?.rawMinor == null)
        ? '—'
        : '${s!.rawMajor!.toStringAsFixed(1)} / ${s.rawMinor!.toStringAsFixed(1)}';
    final String orient = s?.rawOrientation == null
        ? '—'
        : '${(s!.rawOrientation! * 180 / math.pi).toStringAsFixed(1)}°';
    final String press = (s?.pressure == null || s?.size == null)
        ? '—'
        : '${s!.pressure!.toStringAsFixed(3)} / ${s.size!.toStringAsFixed(3)}';
    final String kind = s?.kind.name ?? '—';

    final String vert = est?.verticalAngleDeg == null
        ? '—'
        : '${est!.verticalAngleDeg!.toStringAsFixed(1)}°';
    final String vertConf = est == null
        ? ''
        : '置信度 ${(est.verticalConfidence * 100).round()}%';
    final String horiz = est?.horizontalAngleDeg == null
        ? '—'
        : '${est!.horizontalAngleDeg!.toStringAsFixed(1)}°';
    final String horizConf = est == null
        ? ''
        : '置信度 ${(est.horizontalConfidence * 100).round()}%'
            '${est.rootDirectionDeg == null ? '' : ' · 根部 ${_compass(est.rootDirectionDeg!)}'}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                _group('系统反馈参数'),
                _row(context, '手指坐标（逻辑 px）', pos),
                _row(context, '归一化位置 (u, v)', norm),
                _row(context, 'touchMajor / touchMinor（px）', ellipse),
                _row(context, '椭圆方向 orientation', orient),
                _row(context, 'pressure / size', press),
                _row(context, '工具类型', kind),
                const Divider(height: 22),
                _group('角度估计'),
                _row(context, '垂直角（轴线↔屏幕）', vert, sub: vertConf),
                _row(context, '水平角（投影↔竖直参考线）', horiz, sub: horizConf),
                const Divider(height: 22),
                _group('校准'),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        cal.isCalibrated
                            ? '已校准：基线比 ${cal.baseRatio.toStringAsFixed(3)}（${cal.sampleCount} 样本）'
                            : '未校准：按圆形指腹假设估计，置信度偏低',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    progress > 0 && progress < 1
                        ? SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              value: progress,
                              strokeWidth: 3,
                            ),
                          )
                        : FilledButton.tonal(
                            onPressed: onCalibrate,
                            child: const Text('垂直校准'),
                          ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(String title) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      );

  Widget _row(BuildContext context, String name, String value, {String? sub}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 168,
            child: Text(
              name,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (sub != null && sub.isNotEmpty)
                  Text(
                    sub,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _compass(double deg) {
    const names = ['↑', '↗', '→', '↘', '↓', '↙', '←', '↖'];
    final int idx = ((deg % 360 + 360) % 360 / 45).round() % 8;
    return names[idx];
  }
}
