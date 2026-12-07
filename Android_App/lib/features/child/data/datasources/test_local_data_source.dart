import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Blob representation for locally persisted test progress (§7.3).
class TestProgressBlob {
  const TestProgressBlob({
    required this.testId,
    required this.answers,
    required this.flagged,
    required this.remainingSeconds,
    required this.updatedAt,
  });

  final String testId;
  final Map<int, String> answers;
  final Set<int> flagged;
  final int remainingSeconds;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'test_id': testId,
        'answers': answers.map((k, v) => MapEntry(k.toString(), v)),
        'flagged': flagged.toList(),
        'remaining_seconds': remainingSeconds,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory TestProgressBlob.fromJson(Map<String, dynamic> json) {
    final rawAnswers = json['answers'] as Map? ?? {};
    final answersMap = <int, String>{};
    rawAnswers.forEach((k, v) {
      final qNum = int.tryParse(k.toString());
      if (qNum != null) {
        answersMap[qNum] = v?.toString() ?? '';
      }
    });

    final rawFlagged = json['flagged'] as List? ?? [];
    final flaggedSet = rawFlagged
        .map((e) => int.tryParse(e.toString()))
        .whereType<int>()
        .toSet();

    return TestProgressBlob(
      testId: json['test_id'] as String? ?? '',
      answers: answersMap,
      flagged: flaggedSet,
      remainingSeconds: json['remaining_seconds'] as int? ?? 0,
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Interface for local test session progress & submission flag persistence.
abstract interface class TestLocalDataSource {
  Future<void> saveInProgress(TestProgressBlob blob);
  Future<TestProgressBlob?> getInProgress(String testId);
  Future<void> clearInProgress(String testId);
  Future<void> markSubmitted(String testId);
  Future<bool> isSubmitted(String testId);
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers);
  Future<Map<String, String>?> getSubmittedAnswers(String testId);
  Future<void> clearSubmittedAnswers(String testId);
}

/// Concrete implementation of [TestLocalDataSource] using [SharedPreferences].
class TestLocalDataSourceImpl implements TestLocalDataSource {
  const TestLocalDataSourceImpl({
    required SharedPreferences preferences,
  }) : _prefs = preferences;

  final SharedPreferences _prefs;

  static String inProgressKey(String testId) => 'test_in_progress_$testId';
  static String submittedKey(String testId) => 'submitted_$testId';
  static String submittedAnswersKey(String testId) => 'submitted_answers_$testId';

  @override
  Future<void> saveInProgress(TestProgressBlob blob) async {
    final jsonStr = jsonEncode(blob.toJson());
    await _prefs.setString(inProgressKey(blob.testId), jsonStr);
  }

  @override
  Future<TestProgressBlob?> getInProgress(String testId) async {
    final jsonStr = _prefs.getString(inProgressKey(testId));
    if (jsonStr == null || jsonStr.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      return TestProgressBlob.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearInProgress(String testId) async {
    await _prefs.remove(inProgressKey(testId));
  }

  @override
  Future<void> markSubmitted(String testId) async {
    await _prefs.setBool(submittedKey(testId), true);
  }

  @override
  Future<bool> isSubmitted(String testId) async {
    return _prefs.getBool(submittedKey(testId)) ?? false;
  }

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async {
    final str = jsonEncode(answers);
    await _prefs.setString(submittedAnswersKey(testId), str);
  }

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async {
    final str = _prefs.getString(submittedAnswersKey(testId));
    if (str == null || str.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(str) as Map;
      return decoded.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearSubmittedAnswers(String testId) async {
    await _prefs.remove(submittedAnswersKey(testId));
  }
}
