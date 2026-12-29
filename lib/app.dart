import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_strings.dart';
import 'core/router/app_router.dart';
import 'core/router/circular_reveal.dart';
import 'core/theme/app_theme.dart';
import 'features/reminders/reminder_host.dart';

class MediTrackApp extends ConsumerWidget {
  const MediTrackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ReminderHost(
      child: MaterialApp.router(
        // Remembers the tap that page reveals start from.
        builder: (_, child) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) => lastTapPosition = event.position,
          child: child,
        ),
        title: AppStrings.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: ref.watch(routerProvider),
      ),
    );
  }
}
