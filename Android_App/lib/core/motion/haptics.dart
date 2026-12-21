import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../session/session_providers.dart';

/// Central haptics helper with a user-configurable vibration toggle (`Task 14.2`).
abstract final class EklavyaHaptics {
  static const String prefsKey = 'eklavya.settings.vibration';

  /// Global runtime toggle synchronized with Settings -> "Vibration".
  static bool enabled = true;

  /// Light impact for palette tile taps & card selections.
  static Future<void> lightImpact() async {
    if (!enabled) return;
    await HapticFeedback.lightImpact();
  }

  /// Medium impact for submit / confirm actions.
  static Future<void> mediumImpact() async {
    if (!enabled) return;
    await HapticFeedback.mediumImpact();
  }

  /// Selection tick for filter chips and segmented tabs.
  static Future<void> selectionClick() async {
    if (!enabled) return;
    await HapticFeedback.selectionClick();
  }
}

/// Persisted vibration preference controller (`Settings -> Vibration`).
class VibrationSettingsNotifier extends StateNotifier<bool> {
  VibrationSettingsNotifier({SharedPreferences? preferences})
      : _prefs = preferences,
        super(preferences?.getBool(EklavyaHaptics.prefsKey) ?? true) {
    EklavyaHaptics.enabled = state;
  }

  final SharedPreferences? _prefs;

  Future<void> setEnabled(bool value) async {
    state = value;
    EklavyaHaptics.enabled = value;
    await _prefs?.setBool(EklavyaHaptics.prefsKey, value);
  }
}

final vibrationEnabledProvider =
    StateNotifierProvider<VibrationSettingsNotifier, bool>((ref) {
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {
    // Allow tests that do not override sharedPreferencesProvider to use default.
  }
  return VibrationSettingsNotifier(preferences: prefs);
});
