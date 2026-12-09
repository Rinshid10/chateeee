import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/app_lock/presentation/app_lock_gate.dart';
import 'features/calls/presentation/call_gate.dart';
import 'features/settings/application/theme_mode_controller.dart';

class LeafChatApp extends ConsumerWidget {
  const LeafChatApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'radiooooyeeee',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: ref.watch(routerProvider),
      // The MPIN lock covers every screen, whatever route is showing; the
      // call screen sits under it so a locked app stays locked.
      builder: (context, child) =>
          AppLockGate(child: CallGate(child: child ?? const SizedBox.shrink())),
    );
  }
}
