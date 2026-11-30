import 'dart:async';
import 'dart:ui' show Offset, Size;

import 'package:flutter/services.dart' show EventChannel;

import '../models/touch_sample.dart';

/// 从 Android 原生 EventChannel 读取原始触摸帧，
/// 并将设备物理像素换算为逻辑像素。
///
/// 通道名必须与 MainActivity.kt 中的 CHANNEL 一致。
class TouchSource {
  TouchSource({
    required double devicePixelRatio,
    required Size logicalSize,
  })  : _dpr = devicePixelRatio,
        _size = logicalSize;

  final double _dpr;
  final Size _size;

  static const EventChannel _channel = EventChannel('fle/touch_events');

  Stream<TouchFrame>? _frames;

  Stream<TouchFrame> get frames =>
      _frames ??= _channel.receiveBroadcastStream().map<TouchFrame>(_decode);

  TouchFrame _decode(Object? raw) {
    try {
      if (raw is! Map) {
        return const TouchFrame(action: -1, actionIndex: -1, pointers: []);
      }
      final int action = _toInt(raw['action']) ?? -1;
      final int actionIndex = _toInt(raw['actionIndex']) ?? 0;
      final list = raw['pointers'];
      final pointers = <TouchSample>[];
      if (list is List) {
        for (final item in list) {
          if (item is Map) pointers.add(_decodePointer(item));
        }
      }
      return TouchFrame(action: action, actionIndex: actionIndex, pointers: pointers);
    } catch (_) {
      // 单帧解析失败不应中断整个流
      return const TouchFrame(action: -1, actionIndex: -1, pointers: []);
    }
  }

  TouchSample _decodePointer(Map raw) {
    final double x = _toDouble(raw['x']) ?? 0;
    final double y = _toDouble(raw['y']) ?? 0;
    final double? majorRaw = _toDouble(raw['major']);
    final double? minorRaw = _toDouble(raw['minor']);
    final double? orientation = _toDouble(raw['orientation']);

    final Offset pos = Offset(x / _dpr, y / _dpr);

    return TouchSample(
      id: _toInt(raw['id']) ?? 0,
      position: pos,
      timestampMs: _toInt(raw['ts']) ?? 0,
      kind: _decodeKind(_toInt(raw['toolType'])),
      radiusMajor: majorRaw != null && majorRaw > 0 ? majorRaw / _dpr : null,
      radiusMinor: minorRaw != null && minorRaw > 0 ? minorRaw / _dpr : null,
      contactOrientation: orientation,
      pressure: _toDouble(raw['pressure']),
      size: _toDouble(raw['size']),
      u: _size.width > 0 ? pos.dx / _size.width : null,
      v: _size.height > 0 ? pos.dy / _size.height : null,
      rawMajor: majorRaw,
      rawMinor: minorRaw,
      rawOrientation: orientation,
    );
  }

  static TouchKind _decodeKind(int? toolType) {
    switch (toolType) {
      case 1:
        return TouchKind.finger;
      case 2:
        return TouchKind.stylus;
      case 3:
        return TouchKind.mouse;
      default:
        return TouchKind.unknown;
    }
  }

  static int? _toInt(Object? v) => v is num ? v.toInt() : null;
  static double? _toDouble(Object? v) => v is num ? v.toDouble() : null;
}
