import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/config/app_config.dart';
import 'core/design_system/components/glass_card.dart';
import 'core/design_system/eklavya_theme.dart';
import 'core/design_system/glass_page_background.dart';
import 'core/design_system/tokens/colors.dart';
import 'core/design_system/tokens/spacing.dart';
import 'core/design_system/tokens/typography.dart';
import 'core/logging/app_logger.dart';
import 'core/session/session_providers.dart';

/// Installs global framework and async platform error handlers forwarding
/// sanitized diagnostics to [AppLogger].
void configureGlobalErrorHandlers() {
  FlutterError.onError = (FlutterErrorDetails details) {
    AppLogger.error(
      'Unhandled Flutter framework error',
      tag: 'flutter',
      error: details.exception,
      stackTrace: details.stack,
    );
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    AppLogger.error(
      'Unhandled platform dispatcher error',
      tag: 'platform',
      error: error,
      stackTrace: stack,
    );
    return true;
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureGlobalErrorHandlers();

  try {
    final appConfig = AppConfig.fromEnvironment();
    final sharedPreferences = await SharedPreferences.getInstance();

    AppLogger.info(
      'Initialized eKlAVYA (${appConfig.isRelease ? 'release' : 'debug'})',
      tag: 'startup',
    );

    runApp(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(appConfig),
          sharedPreferencesProvider.overrideWithValue(sharedPreferences),
        ],
        child: const EklavyaApp(),
      ),
    );
  } catch (error, stackTrace) {
    AppLogger.error(
      'Application initialization failed',
      tag: 'startup',
      error: error,
      stackTrace: stackTrace,
    );
    runApp(const _BootstrapErrorApp());
  }
}

class _BootstrapErrorApp extends StatelessWidget {
  const _BootstrapErrorApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'eKlAVYA',
      theme: EklavyaTheme.lightTheme,
      themeMode: ThemeMode.light,
      debugShowCheckedModeBanner: false,
      home: GlassPageBackground(
        staticOrbs: true,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(EklavyaSpacing.s6),
              child: GlassCard(
                padding: const EdgeInsets.all(EklavyaSpacing.s6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 40,
                      color: EklavyaColors.error,
                    ),
                    const SizedBox(height: EklavyaSpacing.s3),
                    const Text(
                      'Startup Configuration Error',
                      style: EklavyaTypography.h3,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: EklavyaSpacing.s2),
                    Text(
                      'Unable to initialize application services. Please verify configuration and restart.',
                      style: EklavyaTypography.bodySmall.copyWith(
                        color: EklavyaColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
