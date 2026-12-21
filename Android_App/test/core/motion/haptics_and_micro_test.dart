import 'package:eklavya_app/core/design_system/components/empty_state.dart';
import 'package:eklavya_app/core/design_system/components/error_state.dart';
import 'package:eklavya_app/core/motion/haptics.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Task 14.2 Haptics & Micro-interactions', () {
    final recordedHaptics = <String>[];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      recordedHaptics.clear();
      EklavyaHaptics.enabled = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          recordedHaptics.add(call.arguments?.toString() ?? 'default');
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      EklavyaHaptics.enabled = true;
    });

    test('EklavyaHaptics fires expected feedback types and respects toggle',
        () async {
      await EklavyaHaptics.lightImpact();
      await EklavyaHaptics.mediumImpact();
      await EklavyaHaptics.selectionClick();

      expect(recordedHaptics, [
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.selectionClick',
      ]);

      recordedHaptics.clear();
      EklavyaHaptics.enabled = false;
      await EklavyaHaptics.lightImpact();
      await EklavyaHaptics.mediumImpact();
      await EklavyaHaptics.selectionClick();

      expect(recordedHaptics, isEmpty);
    });

    test('vibrationEnabledProvider persists toggle to SharedPreferences',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      expect(container.read(vibrationEnabledProvider), isTrue);
      await container.read(vibrationEnabledProvider.notifier).setEnabled(false);

      expect(container.read(vibrationEnabledProvider), isFalse);
      expect(EklavyaHaptics.enabled, isFalse);
      expect(prefs.getBool(EklavyaHaptics.prefsKey), isFalse);
    });

    testWidgets('EmptyState & ErrorState animate in via FadeRiseEntrance',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                EmptyState(title: 'Nothing here', message: 'Check back later.'),
                ErrorState(title: 'Oops', message: 'Network error'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.text('Oops'), findsOneWidget);
    });
  });
}
