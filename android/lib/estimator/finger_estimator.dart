import 'dart:math' as math;
import 'dart:ui' show Offset;

import '../models/finger_estimate.dart';
import '../models/touch_sample.dart';

/// 垂直按压校准档案。
///
/// [baseRatio] 为用户垂直按压（轴线≈屏幕法线）时 minor/major 的基线比值。
/// 指腹天然呈椭圆形的用户的 baseRatio < 1；未校准时按 1.0（圆形指腹）估计，
/// 置信度相应降低。
class CalibrationProfile {
  const CalibrationProfile(this.baseRatio, this.sampleCount);

  final double baseRatio;
  final int sampleCount;

  static const CalibrationProfile uncalibrated = CalibrationProfile(1.0, 0);

  bool get isCalibrated => sampleCount > 0;
}

/// 手指姿态估计器（纯 Dart，不依赖 Flutter，可单测、可移植）。
///
/// 模型假设（MVP v0，所有权重/阈值均为占位初值，需真机数据标定）：
///
/// 1. 垂直角：接触椭圆满足 minor/major ≈ baseRatio · cos(θn)，
///    其中 θn 为轴线与屏幕法线的夹角。
///    轴线与屏幕平面的夹角 = 90° − θn。
///
/// 2. 水平角：椭圆长轴方向即轴线在屏幕上的投影方向（仅取 0..90°）。
///    长轴是一条线，存在 180° 歧义，用触摸轨迹速度的反方向作为弱先验
///    消解；先验不可用时方向置 null，绝不猜测。
///
/// 3. 遮挡区域：从触摸点沿“手指根部方向”延伸的旋转圆角矩形，
///    长度随 θn 增大（手指越倾斜，指身离屏投影越长）。
class FingerEstimator {
  CalibrationProfile _calibration = CalibrationProfile.uncalibrated;

  int? _trackedId;
  TouchSample? _lastSample;
  FingerEstimate? _lastEstimate;
  final List<TouchSample> _trail = <TouchSample>[];

  bool _calCollecting = false;
  final List<double> _calRatios = <double>[];

  // ---- 可调参数（占位初值） ----
  static const int _trailLimit = 96;
  static const int _trailWindowMs = 1200;
  static const int _velocitySpan = 6; // 取最近 N 个采样算速度
  static const double _minSpeedPxPerMs = 0.12; // 低于此速度视为静止
  static const int _calTargetCount = 40; // 校准目标采样数
  static const double _elongGateMin = 0.05; // 椭圆拉长度门槛（水平角才有意义）
  static const double _elongGateSpan = 0.25;

  CalibrationProfile get calibration => _calibration;

  /// 0 = 未在收集；0..1 = 收集进度
  double get calibrationProgress =>
      _calCollecting ? (_calRatios.length / _calTargetCount).clamp(0.0, 1.0) : 0.0;

  TouchSample? get lastSample => _lastSample;

  /// 当前（或最近一次手势的）估计结果；手势结束后保留供读取
  FingerEstimate? get currentEstimate => _lastEstimate;

  /// 开始收集垂直按压校准样本（用户下一次静止垂直按压若干次即可）
  void startCalibration() {
    _calCollecting = true;
    _calRatios.clear();
  }

  void cancelCalibration() {
    _calCollecting = false;
    _calRatios.clear();
  }

  /// 输入一帧原生触摸数据
  void onFrame(TouchFrame frame) {
    switch (frame.action) {
      case TouchActions.down:
      case TouchActions.pointerDown:
        final int idx =
            frame.action == TouchActions.down ? 0 : frame.actionIndex;
        if (idx >= 0 && idx < frame.pointers.length) {
          final s = frame.pointers[idx];
          if (s.kind == TouchKind.finger) {
            if (_trackedId == null) {
              _trackedId = s.id;
              _trail.clear();
            }
            if (s.id == _trackedId) {
              _push(s);
              _lastSample = s;
              _lastEstimate = _estimate(s);
            }
          }
        }
        break;

      case TouchActions.move:
        if (_trackedId != null) {
          TouchSample? s;
          for (final p in frame.pointers) {
            if (p.id == _trackedId) {
              s = p;
              break;
            }
          }
          if (s != null) {
            _push(s);
            _lastSample = s;
            _lastEstimate = _estimate(s);
            _feedCalibration(s);
          }
        }
        break;

      case TouchActions.up:
      case TouchActions.pointerUp:
        final int idx =
            frame.action == TouchActions.up ? 0 : frame.actionIndex;
        if (idx >= 0 && idx < frame.pointers.length) {
          final s = frame.pointers[idx];
          if (s.id == _trackedId) _endGesture();
        }
        break;

      case TouchActions.cancel:
        _endGesture();
        break;

      default:
        break;
    }
  }

  void _endGesture() {
    _trackedId = null;
    _trail.clear();
  }

  void _push(TouchSample s) {
    _trail.add(s);
    while (_trail.length > _trailLimit) {
      _trail.removeAt(0);
    }
    final int cutoff = s.timestampMs - _trailWindowMs;
    while (_trail.length > 2 && _trail.first.timestampMs < cutoff) {
      _trail.removeAt(0);
    }
  }

  // ---------------- 估计核心 ----------------

  FingerEstimate _estimate(TouchSample s) {
    final major = s.radiusMajor;
    final minor = s.radiusMinor;
    if (major == null || minor == null || major <= 0) {
      // 椭圆数据不可用：只回传样本，不做任何估计
      return FingerEstimate(sample: s);
    }

    final double ratio = (minor / major).clamp(0.0, 1.0);
    final double base = math.max(_calibration.baseRatio, 0.05);

    // 垂直角：ratio ≈ base · cos(θn)
    final double cosT = (ratio / base).clamp(0.0, 1.0);
    final double tiltFromNormal = math.acos(cosT); // 0..π/2
    final double verticalDeg = 90.0 - tiltFromNormal * 180.0 / math.pi;

    // 椭圆拉长度（0 = 圆，方向不可辨）
    final double elong = (1.0 - ratio / base).clamp(0.0, 1.0);

    // 方向消解
    final Offset? rootDir = _resolveRootDirection(s);
    final double? rootDeg = rootDir == null
        ? null
        : math.atan2(rootDir.dx, -rootDir.dy) * 180.0 / math.pi;

    // 水平角
    double? horizontalDeg;
    if (s.contactOrientation != null) {
      horizontalDeg =
          (s.contactOrientation!.abs() * 180.0 / math.pi).clamp(0.0, 90.0);
    } else if (rootDir != null) {
      horizontalDeg =
          math.atan2(rootDir.dx.abs(), rootDir.dy.abs()) * 180.0 / math.pi;
    }

    // 置信度（占位公式，需标定）
    final double vConf = _verticalConfidence(s);
    final double hConf = _horizontalConfidence(elong, rootDir != null);

    // 遮挡区域
    final double len = major * (1.0 + 5.0 * math.sin(tiltFromNormal));
    final double width = major * 1.9;
    OcclusionRegion? likely;
    OcclusionRegion? conservative;
    if (rootDir != null) {
      final double angle = math.atan2(rootDir.dx, -rootDir.dy);
      likely = OcclusionRegion(
        center: s.position + rootDir * (len / 2),
        angleRad: angle,
        length: len,
        width: width,
      );
      conservative = OcclusionRegion(
        center: s.position + rootDir * (len * 0.7),
        angleRad: angle,
        length: len * 1.45,
        width: width * 1.4,
      );
    } else {
      // 方向未知：沿长轴线的对称保守区域
      final double angle = s.contactOrientation ?? 0.0;
      conservative = OcclusionRegion(
        center: s.position,
        angleRad: angle,
        length: len * 1.2,
        width: width * 1.4,
      );
    }

    return FingerEstimate(
      sample: s,
      verticalAngleDeg: verticalDeg,
      verticalConfidence: vConf,
      horizontalAngleDeg: horizontalDeg,
      rootDirectionDeg: rootDeg == null ? null : (rootDeg + 360.0) % 360.0,
      horizontalConfidence: horizontalDeg == null ? 0.0 : hConf,
      likelyRegion: likely,
      conservativeRegion: conservative,
    );
  }

  /// 消解“手指根部”方向：椭圆长轴 ± 先验，返回单位向量或 null
  Offset? _resolveRootDirection(TouchSample s) {
    final v = _velocity();
    final bool moving = v != null && v.distance >= _minSpeedPxPerMs;

    Offset? prior;
    if (moving) {
      // 滑动时手指根部通常在移动方向的反侧（弱先验）
      prior = -v / v.distance;
    } else {
      prior = _positionPrior(s);
    }

    final o = s.contactOrientation;
    if (o != null) {
      // 假设：orientation = 0 时长轴竖直，正值顺时针（真机验证后修正）
      final Offset axis = Offset(math.sin(o), -math.cos(o));
      if (prior != null) {
        final double dot = prior.dx * axis.dx + prior.dy * axis.dy;
        return dot >= 0 ? axis : Offset(-axis.dx, -axis.dy);
      }
      return null; // 有轴线但无先验：方向未知
    }

    // 无椭圆方向：仅在移动时可给出粗略兜底
    return moving ? prior : null;
  }

  /// 位置先验（极弱）：屏幕下半区触摸，根部大概率朝下
  Offset? _positionPrior(TouchSample s) {
    final u = s.v; // 归一化纵向位置
    if (u == null) return null;
    if (u > 0.6) return const Offset(0, 1);
    if (u < 0.4) return const Offset(0, -1);
    return null;
  }

  /// 最近几个采样的平均速度（逻辑像素/ms）
  Offset? _velocity() {
    if (_trail.length < 2) return null;
    final int start =
        math.max(0, _trail.length - _velocitySpan - 1);
    final a = _trail[start];
    final b = _trail.last;
    final int dt = b.timestampMs - a.timestampMs;
    if (dt <= 0) return null;
    return (b.position - a.position) / dt.toDouble();
  }

  double _verticalConfidence(TouchSample s) {
    double c = _calibration.isCalibrated ? 0.55 : 0.3;
    final recent = _recentRatios(6);
    if (recent.length >= 3) {
      double mn = recent[0], mx = recent[0], sum = 0;
      for (final r in recent) {
        mn = math.min(mn, r);
        mx = math.max(mx, r);
        sum += r;
      }
      final double spread = sum > 0 ? (mx - mn) / (sum / recent.length) : 1.0;
      c += 0.25 * (1.0 - spread.clamp(0.0, 1.0));
    }
    final p = s.pressure;
    if (p != null && p < 0.15) c *= 0.7; // 按压过轻，椭圆不稳
    return c.clamp(0.0, 1.0);
  }

  double _horizontalConfidence(double elong, bool directionKnown) {
    final double gate =
        ((elong - _elongGateMin) / _elongGateSpan).clamp(0.0, 1.0);
    return (gate * 0.6 + (directionKnown ? 0.4 : 0.0)).clamp(0.0, 1.0);
  }

  List<double> _recentRatios(int n) {
    final out = <double>[];
    for (final t in _trail.reversed) {
      final mj = t.radiusMajor;
      final mn = t.radiusMinor;
      if (mj != null && mn != null && mj > 0) {
        out.add((mn / mj).clamp(0.0, 1.0));
        if (out.length >= n) break;
      }
    }
    return out;
  }

  // ---------------- 校准 ----------------

  void _feedCalibration(TouchSample s) {
    if (!_calCollecting) return;
    final v = _velocity();
    final bool stationary = v == null || v.distance < _minSpeedPxPerMs;
    final major = s.radiusMajor;
    final minor = s.radiusMinor;
    if (stationary && major != null && minor != null && major > 0) {
      _calRatios.add((minor / major).clamp(0.0, 1.0));
    } else if (v != null && v.distance >= _minSpeedPxPerMs) {
      // 校准期间明显滑动：作废本次收集，避免污染基线
      _calRatios.clear();
    }
    if (_calRatios.length >= _calTargetCount) {
      _finishCalibration();
    }
  }

  void _finishCalibration() {
    _calCollecting = false;
    if (_calRatios.length < 10) return;
    final sorted = List<double>.of(_calRatios)..sort();
    final double median = sorted[sorted.length ~/ 2];
    _calibration =
        CalibrationProfile(median.clamp(0.3, 1.0), _calRatios.length);
    _calRatios.clear();
  }
}
