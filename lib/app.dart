import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_controller.dart';
import 'routing/app_router.dart';

class MeetingAssistantApp extends ConsumerStatefulWidget {
  const MeetingAssistantApp({super.key});

  @override
  ConsumerState<MeetingAssistantApp> createState() =>
      _MeetingAssistantAppState();
}

class _MeetingAssistantAppState extends ConsumerState<MeetingAssistantApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // 回到前景時檢查憑證是否已過期:手機休眠期間到期計時器不會走。
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(authControllerProvider.notifier).checkExpiry(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: router,
      locale: const Locale('zh', 'TW'),
      supportedLocales: const [
        Locale('zh', 'TW'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
