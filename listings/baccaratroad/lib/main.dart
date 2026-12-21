import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'gate/gate_screen.dart';
import 'push/push_service.dart';
import 'theme/app_colors.dart';
import 'tracking/tracking_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.feltDeep,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // 启动路径上不放任何可能卡住的原生调用 —— runApp 之前一挂就是纯黑屏。
  // ignore: discarded_futures
  PushService.instance.initFirebase();
  // ignore: discarded_futures
  TrackingService.instance.init();

  runApp(const BaccaratRoadApp());
}

class BaccaratRoadApp extends StatelessWidget {
  const BaccaratRoadApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Baccarat Road',
      // 前台推送弹窗要有 context，PushService 手上没有，靠这个 key 拿。
      navigatorKey: PushService.navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.felt,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.gold,
          brightness: Brightness.dark,
        ),
      ),
      home: const GateScreen(),
    );
  }
}
