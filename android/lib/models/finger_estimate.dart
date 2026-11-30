import 'dart:ui' show Offset;

import 'touch_sample.dart';

/// 遮挡区域：以 [center] 为中心、沿 [angleRad] 方向的旋转圆角矩形。
///
/// [angleRad] 为长轴相对竖直参考线的旋转角（弧度，顺时针为正），
/// [length] 为沿长轴方向的长度，[width] 为宽度，均为逻辑像素。
class OcclusionRegion {
  const OcclusionRegion({
    required this.center,
    required this.angleRad,
    required this.length,
    required this.width,
  });

  final Offset center;
  final double angleRad;
  final double length;
  final double width;
}

/// 单次手指姿态估计结果。
///
/// 约定：
/// - [verticalAngleDeg]：手指轴线与屏幕平面的夹角（90° = 垂直屏幕）；
/// - [horizontalAngleDeg]：轴线在屏幕上的投影与竖直参考线的夹角（0..90°，
///   椭圆长轴是一条线，不含 180° 歧义）；
/// - [rootDirectionDeg]：手指根部方位（0° = 正上，顺时针，0..360°），
///   null 表示方向消解失败（不允许瞎猜）。
class FingerEstimate {
  const FingerEstimate({
    required this.sample,
    this.verticalAngleDeg,
    this.verticalConfidence = 0,
    this.horizontalAngleDeg,
    this.rootDirectionDeg,
    this.horizontalConfidence = 0,
    this.likelyRegion,
    this.conservativeRegion,
  });

  final TouchSample sample;

  final double? verticalAngleDeg;
  final double verticalConfidence; // 0..1

  final double? horizontalAngleDeg;
  final double? rootDirectionDeg;
  final double horizontalConfidence; // 0..1

  /// 最可能的遮挡区域（方向已知时才有）
  final OcclusionRegion? likelyRegion;

  /// 保守避让区域（方向未知时也可能存在，此时为对称区域）
  final OcclusionRegion? conservativeRegion;
}
