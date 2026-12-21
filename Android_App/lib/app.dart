import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'core/design_system/eklavya_theme.dart';
import 'core/design_system/glass_page_background.dart';
import 'router/app_router.dart';

/// Root application widget configuring light-only [EklavyaTheme],
/// [GlassPageBackground] canvas framing, and [appRouterProvider] navigation.
class EklavyaApp extends ConsumerWidget {
  const EklavyaApp({
    super.key,
    this.staticBackgroundOrbs = false,
  });

  /// Disables continuous background orb animation when `true` (useful in golden/widget tests).
  final bool staticBackgroundOrbs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'eKlAVYA',
      theme: EklavyaTheme.lightTheme,
      themeMode: ThemeMode.light,
      routerConfig: router,
      builder: (context, child) => GlassPageBackground(
        staticOrbs: staticBackgroundOrbs,
        child: child ?? const SizedBox.shrink(),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
