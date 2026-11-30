import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../estimator/finger_estimator.dart';
import '../../models/touch_sample.dart';
import '../../services/touch_source.dart';
import '../widgets/occlusion_view.dart';
import '../widgets/params_panel.dart';
import '../widgets/touch_pad.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final TouchSource _source;
  final FingerEstimator _estimator = FingerEstimator();
  StreamSubscription<TouchFrame>? _sub;

  /// UI 刷新节流：触摸采样可达 120Hz+，显示按约 40Hz 刷新；
  /// 手势结束帧强制刷新一次，保证抬起后仍显示最终结果
  int _lastUiTs = 0;
  static const int _uiThrottleMs = 24;

  @override
  void initState() {
    super.initState();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final dpr = view.devicePixelRatio;
    _source = TouchSource(
      devicePixelRatio: dpr,
      logicalSize: view.physicalSize / dpr,
    );
    _sub = _source.frames.listen(_onFrame);
  }

  void _onFrame(TouchFrame frame) {
    _estimator.onFrame(frame);
    if (!mounted) return;
    final bool isEnd = frame.action == TouchActions.up ||
        frame.action == TouchActions.pointerUp ||
        frame.action == TouchActions.cancel;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (isEnd || now - _lastUiTs >= _uiThrottleMs) {
      _lastUiTs = now;
      setState(() {});
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double padSide = constraints.maxWidth;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(flex: 5, child: ParamsPanel(
                  estimator: _estimator,
                  onCalibrate: _estimator.startCalibration,
                )),
                Expanded(flex: 4, child: OcclusionView(
                  estimate: _estimator.currentEstimate,
                )),
                TouchPad(side: padSide),
              ],
            ),
          ),
        );
      },
    );
  }
}
