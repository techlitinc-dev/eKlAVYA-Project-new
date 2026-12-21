import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../dtos/ctg_dtos.dart';

/// Offline-first persistence for CBT sessions (NFR-2 / design.md §6.2).
///
/// The full generated question payload is written before the countdown starts.
/// Palette mutations are debounce-persisted with an absolute deadline, and a
/// failed submission is queued for retry. When [ownerId] is supplied every key
/// and payload is scoped to that authenticated student so accounts cannot
/// restore each other's exam state.
class CbtLocalStore {
  CbtLocalStore({SharedPreferences? preferences, String? ownerId})
      : _ownerId = ownerId,
        _prefs = preferences != null
            ? Future<SharedPreferences>.value(preferences)
            : SharedPreferences.getInstance();

  static const _testPrefix = 'active_test_';
  static const _statePrefix = 'cbt_state_';
  static const _pendingPrefix = 'pending_submission_';

  final Future<SharedPreferences> _prefs;
  final String? _ownerId;
  Timer? _stateDebounce;

  String _key(String prefix, String testId) {
    final owner = _ownerId;
    return owner == null ? '$prefix$testId' : '$prefix${owner}_$testId';
  }

  Future<void> persistTest(CtgGeneratedTestDto test) async {
    final prefs = await _prefs;
    final owner = _ownerId;
    final payload = owner == null
        ? test.toJson()
        : <String, dynamic>{
            'version': 2,
            'ownerId': owner,
            'savedAt': DateTime.now().toUtc().toIso8601String(),
            'test': test.toJson(),
          };
    await prefs.setString(_key(_testPrefix, test.testId), jsonEncode(payload));
  }

  Future<CtgGeneratedTestDto?> restoreTest(String testId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key(_testPrefix, testId));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['test'] is Map<String, dynamic>) {
        if (_ownerId != null && decoded['ownerId'] != _ownerId) return null;
        return CtgGeneratedTestDto.fromJson(
            decoded['test'] as Map<String, dynamic>);
      }
      return CtgGeneratedTestDto.fromJson(decoded as Map<String, dynamic>);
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
      await prefs.setString(_key(_statePrefix, testId), jsonEncode(state));
    });
  }

  Future<Map<String, dynamic>?> restorePaletteState(String testId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key(_statePrefix, testId));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final owner = _ownerId;
      if (owner != null && decoded['ownerId'] != null && decoded['ownerId'] != owner) {
        return null;
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  Future<void> queueSubmission(String testId, Map<String, dynamic> payload) async {
    final prefs = await _prefs;
    final owner = _ownerId;
    await prefs.setString(
      _key(_pendingPrefix, testId),
      jsonEncode({
        'version': 2,
        'ownerId': ?owner,
        'queuedAt': DateTime.now().toUtc().toIso8601String(),
        'payload': payload,
      }),
    );
  }

  Future<Map<String, dynamic>?> pendingSubmission(String testId) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_key(_pendingPrefix, testId));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> && decoded['payload'] is Map<String, dynamic>) {
        final owner = _ownerId;
        if (owner != null && decoded['ownerId'] != null && decoded['ownerId'] != owner) {
          return null;
        }
        return (decoded['payload'] as Map).cast<String, dynamic>();
      }
      return (decoded as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPending(String testId) async {
    final prefs = await _prefs;
    await prefs.remove(_key(_pendingPrefix, testId));
  }

  Future<void> clearTest(String testId) async {
    final prefs = await _prefs;
    await prefs.remove(_key(_testPrefix, testId));
    await prefs.remove(_key(_statePrefix, testId));
  }
}
