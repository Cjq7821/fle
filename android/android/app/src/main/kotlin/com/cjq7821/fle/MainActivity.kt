package com.cjq7821.fle

import android.view.MotionEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * FLE 入口 Activity。
 *
 * 通过重写 dispatchTouchEvent 拦截全部原始 MotionEvent，
 * 将触摸椭圆（touchMajor/touchMinor）、椭圆方向、压力、尺寸等
 * 系统反馈参数经 EventChannel 推送到 Dart 侧。
 *
 * 说明：Flutter 的 PointerEvent 不暴露 touchMajor/touchMinor，
 * 因此必须走原生通道获取完整参数。
 */
class MainActivity : FlutterActivity() {

    private var touchSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    touchSink = events
                }

                override fun onCancel(arguments: Any?) {
                    touchSink = null
                }
            })
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        val sink = touchSink
        if (sink != null) {
            try {
                sink.success(encodeFrame(ev))
            } catch (_: Exception) {
                // 通道异常时忽略本帧，不影响触摸分发
            }
        }
        return super.dispatchTouchEvent(ev)
    }

    private fun encodeFrame(ev: MotionEvent): Map<String, Any> {
        val pointers = ArrayList<Map<String, Any>>(ev.pointerCount)
        for (i in 0 until ev.pointerCount) {
            pointers.add(encodePointer(ev, i))
        }
        val frame = HashMap<String, Any>()
        frame["action"] = ev.actionMasked
        frame["actionIndex"] = ev.actionIndex
        frame["ts"] = ev.eventTime
        frame["pointers"] = pointers
        return frame
    }

    private fun encodePointer(ev: MotionEvent, index: Int): Map<String, Any> {
        val props = ev.getPointerProperties(index)
        val coords = ev.getPointerCoords(index)
        val map = HashMap<String, Any>()
        map["id"] = props.id
        map["x"] = coords.x.toDouble()
        map["y"] = coords.y.toDouble()
        // 部分设备对不可用字段返回 0，Dart 侧统一转换为 null
        if (coords.touchMajor > 0f) map["major"] = coords.touchMajor.toDouble()
        if (coords.touchMinor > 0f) map["minor"] = coords.touchMinor.toDouble()
        map["orientation"] = coords.orientation.toDouble()
        map["pressure"] = coords.pressure.toDouble()
        map["size"] = coords.size.toDouble()
        map["toolType"] = props.toolType
        return map
    }

    companion object {
        private const val CHANNEL = "fle/touch_events"
    }
}
