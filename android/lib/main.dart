import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show SystemChrome, DeviceOrientation;

import 'ui/screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // MVP 仅竖屏，简化坐标与参考线定义
  await SystemChrome.setPreferredOrientations(
    <DeviceOrientation>[DeviceOrientation.portraitUp],
  );
  runApp(const FleApp());
}

class FleApp extends StatelessWidget {
  const FleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FLE',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8BC34A), // 浅绿
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
