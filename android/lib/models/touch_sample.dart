import 'dart:ui' show Offset;

/// 输入类型（对应 Android TOOL_TYPE_*）
enum TouchKind { finger, stylus, mouse, unknown }

/// 一次触摸采样（跨平台统一模型）。
///
/// - 所有几何量均为逻辑像素；
/// - null 表示该平台/设备未提供该数据，禁止用默认值冒充；
/// - raw* 保留系统原始反馈值，仅用于显示与交叉验证。
class TouchSample {
  const TouchSample({
    required this.id,
    required this.position,
    required this.timestampMs,
    required this.kind,
    this.radiusMajor,
    this.radiusMinor,
    this.contactOrientation,
    this.pressure,
    this.size,
    this.u,
    this.v,
    this.rawMajor,
    this.rawMinor,
    this.rawOrientation,
  });

  /// 指针 id（同一手势内保持不变）
  final int id;

  /// 触摸点位置（逻辑像素）
  final Offset position;

  /// 事件时间戳（ms，来自 MotionEvent.eventTime）
  final int timestampMs;
  final TouchKind kind;

  /// 接触椭圆长短半轴（逻辑像素），不可用时为 null
  final double? radiusMajor;
  final double? radiusMinor;

  /// 椭圆长轴方向（弧度）。注意：平台语义需真机验证（见 PROJECT.md）
  final double? contactOrientation;

  final double? pressure;
  final double? size;

  /// 归一化位置 u = x / 屏宽, v = y / 屏高（0..1）
  final double? u;
  final double? v;

  // ---- 系统原始反馈值（显示用） ----
  final double? rawMajor;
  final double? rawMinor;
  final double? rawOrientation;
}

/// 一帧触摸事件（对应一个 MotionEvent）
class TouchFrame {
  const TouchFrame({
    required this.action,
    required this.actionIndex,
    required this.pointers,
  });

  final int action;
  final int actionIndex;
  final List<TouchSample> pointers;
}

/// Android MotionEvent.ACTION_* 镜像
abstract final class TouchActions {
  static const int down = 0;
  static const int up = 1;
  static const int move = 2;
  static const int cancel = 3;
  static const int pointerDown = 5;
  static const int pointerUp = 6;
}
