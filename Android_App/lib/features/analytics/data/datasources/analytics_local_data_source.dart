import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../dto/analytics_dtos.dart';

/// Contract for local analytics persistence (text.md §8).
abstract interface class AnalyticsLocalDataSource {
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers);
  Future<Map<String, String>?> getSubmittedAnswers(String testId);
  Future<void> clearSubmittedAnswers(String testId);

  Future<void> saveLastAnalyticsId(String testId, String analyticsId);
  Future<String?> getLastAnalyticsId(String testId);

  Future<void> cacheReport(AnalyticsReport report);
  Future<AnalyticsReport?> getCachedReport(String analyticsId);
}

/// Concrete implementation of [AnalyticsLocalDataSource] using [SharedPreferences].
class AnalyticsLocalDataSourceImpl implements AnalyticsLocalDataSource {
  const AnalyticsLocalDataSourceImpl({required SharedPreferences preferences})
      : _prefs = preferences;

  final SharedPreferences _prefs;

  static String submittedAnswersKey(String testId) =>
      'submitted_answers_$testId';
  static String lastAnalyticsKey(String testId) => 'last_analytics_$testId';
  static String cachedReportKey(String analyticsId) =>
      'cached_report_$analyticsId';

  @override
  Future<void> saveSubmittedAnswers(
      String testId, Map<String, String> answers) async {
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

  @override
  Future<void> saveLastAnalyticsId(String testId, String analyticsId) async {
    await _prefs.setString(lastAnalyticsKey(testId), analyticsId);
  }

  @override
  Future<String?> getLastAnalyticsId(String testId) async {
    return _prefs.getString(lastAnalyticsKey(testId));
  }

  @override
  Future<void> cacheReport(AnalyticsReport report) async {
    if (report.analyticsId == null || report.analyticsId!.isEmpty) return;
    final str = jsonEncode(report.toJson());
    await _prefs.setString(cachedReportKey(report.analyticsId!), str);
  }

  @override
  Future<AnalyticsReport?> getCachedReport(String analyticsId) async {
    final str = _prefs.getString(cachedReportKey(analyticsId));
    if (str == null || str.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(str) as Map<String, dynamic>;
      return AnalyticsReport.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
