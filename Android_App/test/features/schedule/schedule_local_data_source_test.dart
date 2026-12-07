import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/features/schedule/data/datasources/schedule_local_data_source.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';

void main() {
  late SharedPreferences prefs;
  late ScheduleLocalDataSource localDataSource;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    localDataSource = ScheduleLocalDataSourceImpl(preferences: prefs);
  });

  group('ScheduleLocalDataSource Tests', () {
    const testSchedule = Schedule(
      scheduleId: 'sched_local_123',
      studentId: 'child_456',
      analyticsId: 'analytics_789',
      examType: 'JEE_MAIN',
      examDate: '2027-04-15',
      generatedDate: '2026-11-17T10:00:00Z',
      totalDays: 90,
      dailyStudyHours: 4.0,
      status: 'active',
      days: [
        ScheduleDay(
          dayNumber: 1,
          scheduleDate: '2026-11-18',
          totalHours: 4.0,
          completed: true,
          completionPercentage: 100.0,
        ),
      ],
    );

    test('saveLastSchedule persists JSON under last_schedule_{student_id}', () async {
      await localDataSource.saveLastSchedule('child_456', testSchedule);
      final raw = prefs.getString('last_schedule_child_456');
      expect(raw, isNotNull);
      expect(raw!.contains('sched_local_123'), isTrue);
    });

    test('getLastSchedule decodes cached schedule accurately', () async {
      await localDataSource.saveLastSchedule('child_456', testSchedule);
      final loaded = await localDataSource.getLastSchedule('child_456');
      expect(loaded, isNotNull);
      expect(loaded!.scheduleId, 'sched_local_123');
      expect(loaded.totalDays, 90);
      expect(loaded.days.length, 1);
      expect(loaded.days.first.completed, isTrue);
    });

    test('getLastSchedule returns null when no cache exists or corrupted', () async {
      final absent = await localDataSource.getLastSchedule('unknown_student');
      expect(absent, isNull);

      await prefs.setString('last_schedule_corrupt', '{not_valid_json');
      final corrupt = await localDataSource.getLastSchedule('corrupt');
      expect(corrupt, isNull);
    });

    test('clearLastSchedule removes stored key', () async {
      await localDataSource.saveLastSchedule('child_456', testSchedule);
      expect(prefs.containsKey('last_schedule_child_456'), isTrue);

      await localDataSource.clearLastSchedule('child_456');
      expect(prefs.containsKey('last_schedule_child_456'), isFalse);
    });
  });
}
