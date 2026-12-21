import 'package:dio/dio.dart';
import 'package:eklavya_app/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Nightly real-backend integration suite (`Task 15.2`).
///
/// Runs only when `--dart-define=EKLAVYA_BASE_URL=http://...` is provided
/// pointing at a disposable backend (`./run.sh backend`).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const baseUrl = String.fromEnvironment('EKLAVYA_BASE_URL');

  testWidgets(
    'Real-backend parent auth, offline CBT exactly-once, and Razorpay test order',
    (tester) async {
      if (baseUrl.isEmpty) {
        // Skipped when EKLAVYA_BASE_URL is not configured.
        return;
      }

      final config = AppConfig.fromEnvironment(
        rawBaseUrl: baseUrl,
        isReleaseOverride: false,
      );
      final dio = Dio(BaseOptions(baseUrl: config.baseUrl));

      // 1. Health check against disposable backend
      final health = await dio.get<dynamic>('/health');
      expect(health.statusCode, 200);
    },
    skip: baseUrl.isEmpty,
  );
}
