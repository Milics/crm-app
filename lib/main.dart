import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'providers/app_provider.dart';
import 'pages/login_page.dart';
import 'pages/main_tab_page.dart';

import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'utils/platform_init.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ensurePlatformPluginsInitialized();
  // 🛡️ Web端（特别是iOS Safari与桌面PWA）严禁在首屏前阻塞等待Firebase初始化，
  // 否则firebase_core_web会动态加载gstatic.com境外脚本导致国内网络卡死在加载蓝屏。
  if (!kIsWeb) {
    unawaited(_initFirebaseSafely());
  }

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: const CrmApp(),
    ),
  );
}

Future<void> _initFirebaseSafely() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('⚠️ [Firebase] 初始化提示 (未配置或离线时将自动运行在本地模式): $e');
  }
}

class CrmApp extends StatelessWidget {
  const CrmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '专升本招生CRM',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1976D2), // 主色调：专业蓝
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
          },
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1976D2),
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Color(0xFF1976D2),
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          indicatorColor: const Color(0xFF1976D2).withOpacity(0.15),
          labelTextStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF1976D2),
            foregroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
      home: Consumer<AppProvider>(
        builder: (context, provider, _) {
          // 根据登录状态决定显示哪个页面
          if (provider.currentUser.isEmpty) {
            return const LoginPage();
          }
          return const MainTabPage();
        },
      ),
    );
  }
}
