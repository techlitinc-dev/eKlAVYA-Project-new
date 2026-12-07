import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../dto/schedule_dtos.dart';

/// Contract for local caching of the active schedule (Phase 11 text.md §5.2).
abstract interface class ScheduleLocalDataSource {
  /// Caches the active schedule under key `last_schedule_{student_id}`.
  Future<void> saveLastSchedule(String studentId, Schedule schedule);

  /// Retrieves the cached schedule for [studentId], or null if absent or corrupt.
  Future<Schedule?> getLastSchedule(String studentId);

  /// Clears cached schedule for [studentId].
  Future<void> clearLastSchedule(String studentId);
}

/// SharedPreferences implementation of [ScheduleLocalDataSource].
class ScheduleLocalDataSourceImpl implements ScheduleLocalDataSource {
  const ScheduleLocalDataSourceImpl({required SharedPreferences preferences})
      : _prefs = preferences;

  final SharedPreferences _prefs;

  static String _key(String studentId) => 'last_schedule_$studentId';

  @override
  Future<void> saveLastSchedule(String studentId, Schedule schedule) async {
    final jsonStr = jsonEncode(schedule.toJson());
    await _prefs.setString(_key(studentId), jsonStr);
  }

  @override
  Future<Schedule?> getLastSchedule(String studentId) async {
    final raw = _prefs.getString(_key(studentId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return Schedule.fromJson(decoded);
      }
      if (decoded is Map) {
        return Schedule.fromJson(Map<String, dynamic>.from(decoded));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearLastSchedule(String studentId) async {
    await _prefs.remove(_key(studentId));
  }
}
