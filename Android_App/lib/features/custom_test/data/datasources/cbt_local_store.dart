import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../dtos/ctg_dtos.dart';

/// Offline-first persistence for CBT sessions (NFR-2 / design.md §6.2).
///
/// The full generated question payload is written to SharedPreferences before
/// the countdown starts; palette mutations are debounce-persisted; and a
/// failed submission is queued for retry on reconnect.
class CbtLocalStore {
  CbtLocalStore({SharedPreferences? preferences})
      : _prefs = preferences != null
            ? Future<SharedPreferences>.value(preferences)
            : SharedPreferences.getInstance();

  static const _testPrefix = 'active_test_';
  static const _statePrefix = 'cbt_state_';
  static const _pendingPrefix = 'pending_submission_';

  final Future<SharedPreferences> _prefs;
  Timer? _stateDebounce;

  Future<void> persistTest(CtgGeneratedTestDto test) async {
    final prefs = await _prefs;
    await prefs.setString('$_testPrefix${test.testId}', jsonEncode(test.toJson()));
  }

  Future<CtgGeneratedTestDto?> restoreTest(String testId) async {
    final prefs = await _prefs;
    final raw = prefs.getString('$_testPrefix$testId');
    if (raw == null) return null;
    try {
      return CtgGeneratedTestDto.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Debounced (<50ms) palette-state write; the in-memory mutation itself is
  /// synchronous, so UI latency stays <5ms.
  void persistPaletteStateDebounced(String testId, Map<String, dynamic> state) {
    _stateDebounce?.cancel();
    _stateDebounce = Timer(const Duration(milliseconds: 50), () async {
      final prefs = await _prefs;
      await prefs.setString('$_statePrefix$testId', jsonEncode(state));
    });
  }

  Future<Map<String, dynamic>?> restorePaletteState(String testId) async {
    final prefs = await _prefs;
    final raw = prefs.getString('$_statePrefix$testId');
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> queueSubmission(String testId, Map<String, dynamic> payload) async {
    final prefs = await _prefs;
    await prefs.setString('$_pendingPrefix$testId', jsonEncode(payload));
  }

  Future<Map<String, dynamic>?> pendingSubmission(String testId) async {
    final prefs = await _prefs;
    final raw = prefs.getString('$_pendingPrefix$testId');
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPending(String testId) async {
    final prefs = await _prefs;
    await prefs.remove('$_pendingPrefix$testId');
  }

  Future<void> clearTest(String testId) async {
    final prefs = await _prefs;
    await prefs.remove('$_testPrefix$testId');
    await prefs.remove('$_statePrefix$testId');
  }
}
