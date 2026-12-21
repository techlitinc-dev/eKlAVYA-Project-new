import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cbt_models.dart';

/// SharedPreferences-backed CBT local persistence store using owner-scoped +
/// versioned keys:
/// `eklavya.cbt.v1.<studentId>.<testId>.{payload,palette,index,secondsLeft,deadline}`
/// plus `pending_submission_<testId>` for offline single-shot queuing.
abstract interface class CbtLocalStore {
  Future<void> savePayload({
    required String studentId,
    required CbtTestPayload payload,
  });

  Future<CbtTestPayload?> loadPayload({
    required String studentId,
    required String testId,
  });

  Future<void> savePalette({
    required String studentId,
    required String testId,
    required List<PaletteEntry> palette,
  });

  Future<List<PaletteEntry>?> loadPalette({
    required String studentId,
    required String testId,
  });

  Future<void> saveIndex({
    required String studentId,
    required String testId,
    required int index,
  });

  Future<int?> loadIndex({
    required String studentId,
    required String testId,
  });

  Future<void> saveSecondsLeft({
    required String studentId,
    required String testId,
    required int secondsLeft,
  });

  Future<int?> loadSecondsLeft({
    required String studentId,
    required String testId,
  });

  Future<void> saveDeadline({
    required String studentId,
    required String testId,
    required int deadlineEpochMs,
  });

  Future<int?> loadDeadline({
    required String studentId,
    required String testId,
  });

  Future<CbtRestoredSession?> loadSnapshot({
    required String studentId,
    required String testId,
  });

  Future<bool> hasSavedSession({
    required String studentId,
    required String testId,
  });

  Future<void> savePendingSubmission({
    required String studentId,
    required CbtSubmissionPayload payload,
  });

  Future<CbtSubmissionPayload?> loadPendingSubmission({
    required String studentId,
    required String testId,
  });

  Future<void> clearPendingSubmission({
    required String studentId,
    required String testId,
  });

  Future<void> clear({
    required String studentId,
    required String testId,
  });

  Future<void> clearAllFor(String studentId);
}

/// Concrete [SharedPreferences] implementation of [CbtLocalStore].
class CbtLocalStoreImpl implements CbtLocalStore {
  const CbtLocalStoreImpl({required SharedPreferences preferences})
      : _prefs = preferences;

  final SharedPreferences _prefs;

  static const String keyPrefix = 'eklavya.cbt.v1.';
  static const String _activeOwnerKey = 'eklavya.cbt.v1.active_owner';

  static String payloadKey(String studentId, String testId) =>
      '$keyPrefix$studentId.$testId.payload';

  static String paletteKey(String studentId, String testId) =>
      '$keyPrefix$studentId.$testId.palette';

  static String indexKey(String studentId, String testId) =>
      '$keyPrefix$studentId.$testId.index';

  static String secondsLeftKey(String studentId, String testId) =>
      '$keyPrefix$studentId.$testId.secondsLeft';

  static String deadlineKey(String studentId, String testId) =>
      '$keyPrefix$studentId.$testId.deadline';

  static String pendingSubmissionKey(String studentId, String testId) =>
      '${keyPrefix}pending_submission_${testId}_$studentId';

  static String pendingSubmissionAlias(String testId) =>
      'pending_submission_$testId';

  Future<void> _enforceOwnerBoundary(String studentId) async {
    final activeOwner = _prefs.getString(_activeOwnerKey);
    if (activeOwner != null &&
        activeOwner.isNotEmpty &&
        activeOwner != studentId) {
      await clearAllFor(activeOwner);
    }
    await _prefs.setString(_activeOwnerKey, studentId);
  }

  bool _isForeignOwnerActive(String studentId) {
    final activeOwner = _prefs.getString(_activeOwnerKey);
    return activeOwner != null &&
        activeOwner.isNotEmpty &&
        activeOwner != studentId;
  }

  @override
  Future<void> savePayload({
    required String studentId,
    required CbtTestPayload payload,
  }) async {
    if (studentId.isEmpty || payload.testId.isEmpty) return;
    await _enforceOwnerBoundary(studentId);
    final sanitized = CbtTestPayload(
      testId: payload.testId,
      title: payload.title,
      durationSeconds: payload.durationSeconds,
      serverDeadlineIso: payload.serverDeadlineIso,
      questions: payload.isPractice
          ? payload.questions
          : payload.questions.map((q) => q.copyWithoutAnswerKey()).toList(),
      isPractice: payload.isPractice,
    );
    await _prefs.setString(
      payloadKey(studentId, payload.testId),
      jsonEncode(<String, dynamic>{
        'ownerId': studentId,
        ...sanitized.toJson(),
      }),
    );
  }

  @override
  Future<CbtTestPayload?> loadPayload({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return null;
    if (_isForeignOwnerActive(studentId)) return null;
    final raw = _prefs.getString(payloadKey(studentId, testId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final ownerId = map['ownerId']?.toString();
      if (ownerId != null && ownerId != studentId) {
        return null;
      }
      return CbtTestPayload.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> savePalette({
    required String studentId,
    required String testId,
    required List<PaletteEntry> palette,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return;
    await _enforceOwnerBoundary(studentId);
    await _prefs.setString(
      paletteKey(studentId, testId),
      jsonEncode(palette.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<List<PaletteEntry>?> loadPalette({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return null;
    if (_isForeignOwnerActive(studentId)) return null;
    final raw = _prefs.getString(paletteKey(studentId, testId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map>()
          .map((e) => PaletteEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveIndex({
    required String studentId,
    required String testId,
    required int index,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return;
    await _enforceOwnerBoundary(studentId);
    await _prefs.setInt(indexKey(studentId, testId), index);
  }

  @override
  Future<int?> loadIndex({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return null;
    if (_isForeignOwnerActive(studentId)) return null;
    return _prefs.getInt(indexKey(studentId, testId));
  }

  @override
  Future<void> saveSecondsLeft({
    required String studentId,
    required String testId,
    required int secondsLeft,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return;
    await _enforceOwnerBoundary(studentId);
    await _prefs.setInt(secondsLeftKey(studentId, testId), secondsLeft);
  }

  @override
  Future<int?> loadSecondsLeft({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return null;
    if (_isForeignOwnerActive(studentId)) return null;
    return _prefs.getInt(secondsLeftKey(studentId, testId));
  }

  @override
  Future<void> saveDeadline({
    required String studentId,
    required String testId,
    required int deadlineEpochMs,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return;
    await _enforceOwnerBoundary(studentId);
    await _prefs.setInt(deadlineKey(studentId, testId), deadlineEpochMs);
  }

  @override
  Future<int?> loadDeadline({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return null;
    if (_isForeignOwnerActive(studentId)) return null;
    return _prefs.getInt(deadlineKey(studentId, testId));
  }

  @override
  Future<CbtRestoredSession?> loadSnapshot({
    required String studentId,
    required String testId,
  }) async {
    if (_isForeignOwnerActive(studentId)) {
      final activeOwner = _prefs.getString(_activeOwnerKey);
      if (activeOwner != null && activeOwner.isNotEmpty) {
        await clearAllFor(activeOwner);
      }
      return null;
    }

    final payload = await loadPayload(studentId: studentId, testId: testId);
    if (payload == null) return null;

    final palette = await loadPalette(studentId: studentId, testId: testId) ??
        List<PaletteEntry>.generate(
          payload.questions.length,
          (_) => const PaletteEntry(),
        );
    final index = await loadIndex(studentId: studentId, testId: testId) ?? 0;
    final secondsLeft =
        await loadSecondsLeft(studentId: studentId, testId: testId) ??
            payload.durationSeconds;
    final deadline =
        await loadDeadline(studentId: studentId, testId: testId) ?? 0;

    return CbtRestoredSession(
      studentId: studentId,
      payload: payload,
      palette: palette,
      currentIndex: payload.questions.isEmpty
          ? 0
          : index.clamp(0, payload.questions.length - 1),
      secondsLeft: secondsLeft.clamp(0, payload.durationSeconds),
      deadlineEpochMs: deadline,
    );
  }

  @override
  Future<bool> hasSavedSession({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return false;
    if (_isForeignOwnerActive(studentId)) return false;
    final payload = await loadPayload(studentId: studentId, testId: testId);
    return payload != null;
  }

  @override
  Future<void> savePendingSubmission({
    required String studentId,
    required CbtSubmissionPayload payload,
  }) async {
    if (studentId.isEmpty || payload.testId.isEmpty) return;
    await _enforceOwnerBoundary(studentId);
    final encoded = jsonEncode(payload.toJson());
    await _prefs.setString(
      pendingSubmissionKey(studentId, payload.testId),
      encoded,
    );
    await _prefs.setString(pendingSubmissionAlias(payload.testId), encoded);
  }

  @override
  Future<CbtSubmissionPayload?> loadPendingSubmission({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return null;
    if (_isForeignOwnerActive(studentId)) return null;
    final raw = _prefs.getString(pendingSubmissionKey(studentId, testId)) ??
        _prefs.getString(pendingSubmissionAlias(testId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final parsed =
          CbtSubmissionPayload.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      if (parsed.studentId != studentId) return null;
      return parsed;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearPendingSubmission({
    required String studentId,
    required String testId,
  }) async {
    if (studentId.isEmpty || testId.isEmpty) return;
    await _prefs.remove(pendingSubmissionKey(studentId, testId));
    await _prefs.remove(pendingSubmissionAlias(testId));
  }

  @override
  Future<void> clear({
    required String studentId,
    required String testId,
  }) async {
    await Future.wait(<Future<bool>>[
      _prefs.remove(payloadKey(studentId, testId)),
      _prefs.remove(paletteKey(studentId, testId)),
      _prefs.remove(indexKey(studentId, testId)),
      _prefs.remove(secondsLeftKey(studentId, testId)),
      _prefs.remove(deadlineKey(studentId, testId)),
    ]);
  }

  @override
  Future<void> clearAllFor(String studentId) async {
    if (studentId.isEmpty) return;
    final studentPrefix = '$keyPrefix$studentId.';
    final pendingSuffix = '_$studentId';
    final keysToRemove = <String>[];
    for (final key in _prefs.getKeys()) {
      if (key.startsWith(studentPrefix) ||
          (key.startsWith('${keyPrefix}pending_submission_') &&
              key.endsWith(pendingSuffix))) {
        keysToRemove.add(key);
      }
      if (key.startsWith('pending_submission_')) {
        final raw = _prefs.getString(key);
        if (raw != null && raw.contains('"studentId":"$studentId"')) {
          keysToRemove.add(key);
        }
      }
    }
    for (final key in keysToRemove) {
      await _prefs.remove(key);
    }
    if (_prefs.getString(_activeOwnerKey) == studentId) {
      await _prefs.remove(_activeOwnerKey);
    }
  }
}
