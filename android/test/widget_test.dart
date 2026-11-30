import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';

import 'package:fle/main.dart';

void main() {
  testWidgets('App 冒烟测试：三段布局正常渲染', (WidgetTester tester) async {
    // 模拟竖屏手机视口（应用锁竖屏）
    tester.view.physicalSize = const Size(430 * 3, 932 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const FleApp());

    // 触摸区提示文案存在
    expect(find.text('请在此触摸、滑动'), findsOneWidget);
    // 参数面板首个分组标题存在（ListView 惰性构建，只断言首屏内容）
    expect(find.text('系统反馈参数'), findsOneWidget);
  });
}
