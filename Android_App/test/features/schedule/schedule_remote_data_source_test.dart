import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/features/schedule/data/datasources/schedule_remote_data_source.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';

void main() {
  late Dio dio;
  late ScheduleRemoteDataSource dataSource;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
    dataSource = ScheduleRemoteDataSourceImpl(dio: dio);
  });

  group('ScheduleRemoteDataSource Tests', () {
    test('generateSchedule sends POST /api/schedule/generate with 60s timeout and auth token', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/generate');
            expect(options.method, 'POST');
            expect(options.sendTimeout, const Duration(seconds: 60));
            expect(options.receiveTimeout, const Duration(seconds: 60));
            expect(options.headers['Authorization'], 'Bearer parent_secret_token');

            final body = options.data as Map<String, dynamic>;
            expect(body['student_id'], 'student_abc');
            expect(body['analytics_id'], 'analytics_xyz');
            expect(body['exam_type'], 'JEE_MAIN');
            expect(body['exam_date'], '2027-04-15');
            expect(body['daily_study_hours'], 4.0);

            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {
                  'schedule_id': 'schedule_123',
                  'student_id': 'student_abc',
                  'analytics_id': 'analytics_xyz',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2027-04-15',
                  'generated_date': '2026-11-17T12:00:00Z',
                  'total_days': 100,
                  'daily_study_hours': 4.0,
                  'status': 'active',
                  'days': [],
                  'revision_days': [],
                  'practice_test_days': [],
                  'buffer_days': [],
                  'priority_topics': [],
                },
              ),
            );
          },
        ),
      );

      const request = ScheduleRequest(
        studentId: 'student_abc',
        analyticsId: 'analytics_xyz',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
        dailyStudyHours: 4.0,
      );

      final schedule = await dataSource.generateSchedule(
        request,
        authToken: 'parent_secret_token',
      );
      expect(schedule.scheduleId, 'schedule_123');
      expect(schedule.totalDays, 100);
      expect(schedule.status, 'active');
    });

    test('getSchedule calls GET /api/schedule/{schedule_id}', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/schedule_123');
            expect(options.method, 'GET');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'schedule_id': 'schedule_123',
                  'student_id': 'student_abc',
                  'analytics_id': 'analytics_xyz',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2027-04-15',
                  'generated_date': '2026-11-17T12:00:00Z',
                  'total_days': 100,
                  'daily_study_hours': 4.0,
                  'status': 'active',
                  'days': [],
                  'revision_days': [],
                  'practice_test_days': [],
                  'buffer_days': [],
                  'priority_topics': [],
                },
              ),
            );
          },
        ),
      );

      final schedule = await dataSource.getSchedule('schedule_123');
      expect(schedule.scheduleId, 'schedule_123');
    });

    test('getActiveSchedule returns Schedule when non-null and null when body is null', () async {
      bool returnNull = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/student/student_abc');
            expect(options.queryParameters['status_filter'], 'active');
            if (returnNull) {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: null,
                ),
              );
            } else {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'schedule_id': 'schedule_active_1',
                    'student_id': 'student_abc',
                    'analytics_id': 'analytics_xyz',
                    'exam_type': 'JEE_MAIN',
                    'exam_date': '2027-04-15',
                    'generated_date': '2026-11-17T12:00:00Z',
                    'total_days': 80,
                    'daily_study_hours': 4.0,
                    'status': 'active',
                    'days': [],
                    'revision_days': [],
                    'practice_test_days': [],
                    'buffer_days': [],
                    'priority_topics': [],
                  },
                ),
              );
            }
          },
        ),
      );

      final active = await dataSource.getActiveSchedule('student_abc');
      expect(active, isNotNull);
      expect(active!.scheduleId, 'schedule_active_1');

      returnNull = true;
      final none = await dataSource.getActiveSchedule('student_abc');
      expect(none, isNull);
    });

    test('getStudentHistory calls GET /api/schedule/student/{id}/history with limit', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/student/student_abc/history');
            expect(options.queryParameters['limit'], 5);
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {
                    'schedule_id': 'schedule_hist_1',
                    'student_id': 'student_abc',
                    'analytics_id': 'analytics_xyz',
                    'exam_type': 'JEE_MAIN',
                    'exam_date': '2027-04-15',
                    'generated_date': '2026-11-17T12:00:00Z',
                    'total_days': 60,
                    'daily_study_hours': 3.5,
                    'status': 'completed',
                    'days': [],
                    'revision_days': [],
                    'practice_test_days': [],
                    'buffer_days': [],
                    'priority_topics': [],
                  }
                ],
              ),
            );
          },
        ),
      );

      final history = await dataSource.getStudentHistory('student_abc', limit: 5);
      expect(history.length, 1);
      expect(history.first.scheduleId, 'schedule_hist_1');
      expect(history.first.status, 'completed');
    });

    test('regenerateSchedule calls POST /api/schedule/{id}/regenerate with 60s timeout', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/schedule_123/regenerate');
            expect(options.method, 'POST');
            expect(options.sendTimeout, const Duration(seconds: 60));
            final body = options.data as Map<String, dynamic>;
            expect(body['current_day'], 10);
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'schedule_id': 'schedule_123',
                  'student_id': 'student_abc',
                  'analytics_id': 'analytics_xyz',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2027-04-15',
                  'generated_date': '2026-11-17T12:00:00Z',
                  'total_days': 100,
                  'daily_study_hours': 4.0,
                  'status': 'active',
                  'days': [],
                  'revision_days': [],
                  'practice_test_days': [],
                  'buffer_days': [],
                  'priority_topics': [],
                },
              ),
            );
          },
        ),
      );

      final res = await dataSource.regenerateSchedule(
        'schedule_123',
        const RegenerateRequest(currentDay: 10),
      );
      expect(res.scheduleId, 'schedule_123');
    });

    test('updateSchedule calls PUT /api/schedule/{id} with updates dict', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/schedule_123');
            expect(options.method, 'PUT');
            final body = options.data as Map<String, dynamic>;
            expect(body['updates'], {'status': 'completed', 'daily_study_hours': 5.5});
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'schedule_id': 'schedule_123',
                  'student_id': 'student_abc',
                  'analytics_id': 'analytics_xyz',
                  'exam_type': 'JEE_MAIN',
                  'exam_date': '2027-04-15',
                  'generated_date': '2026-11-17T12:00:00Z',
                  'total_days': 100,
                  'daily_study_hours': 5.5,
                  'status': 'completed',
                  'days': [],
                  'revision_days': [],
                  'practice_test_days': [],
                  'buffer_days': [],
                  'priority_topics': [],
                },
              ),
            );
          },
        ),
      );

      final res = await dataSource.updateSchedule(
        'schedule_123',
        const UpdateScheduleRequest(updates: {'status': 'completed', 'daily_study_hours': 5.5}),
      );
      expect(res.status, 'completed');
      expect(res.dailyStudyHours, 5.5);
    });

    test('updateProgress calls POST /api/schedule/progress/update with child token', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/progress/update');
            expect(options.method, 'POST');
            expect(options.headers['Authorization'], 'Bearer child_token_123');
            final body = options.data as Map<String, dynamic>;
            expect(body['schedule_id'], 'schedule_123');
            expect(body['day_number'], 2);
            expect(body['status'], 'completed');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'schedule_id': 'schedule_123',
                  'day_number': 2,
                  'update_date': '2026-11-17',
                  'status': 'completed',
                  'topics_completed': [],
                  'total_time_spent': 4.0,
                  'completion_percentage': 100.0,
                  'next_day_adjustments': [],
                },
              ),
            );
          },
        ),
      );

      const update = ProgressUpdate(
        scheduleId: 'schedule_123',
        dayNumber: 2,
        updateDate: '2026-11-17',
        status: 'completed',
        totalTimeSpent: 4.0,
        completionPercentage: 100.0,
      );

      final res = await dataSource.updateProgress(update, authToken: 'child_token_123');
      expect(res.dayNumber, 2);
      expect(res.status, 'completed');
      expect(res.completionPercentage, 100.0);
    });

    test('getProgressSummary calls GET /api/schedule/progress/{id}', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/progress/schedule_123');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'schedule_id': 'schedule_123',
                  'total_days': 100,
                  'days_completed': 15,
                  'days_remaining': 85,
                  'total_topics': 80,
                  'topics_completed': 12,
                  'topics_remaining': 68,
                  'total_hours_studied': 60.0,
                  'completion_percentage': 15.0,
                  'days_behind': 0,
                  'days_ahead': 1,
                  'average_daily_study_time': 4.0,
                  'current_study_streak': 5,
                  'status': 'active',
                  'exam_date': '2027-04-15',
                  'days_until_exam': 148,
                },
              ),
            );
          },
        ),
      );

      final summary = await dataSource.getProgressSummary('schedule_123');
      expect(summary.daysCompleted, 15);
      expect(summary.currentStudyStreak, 5);
      expect(summary.completionPercentage, 15.0);
    });

    test('getTodayEnrichment calls GET /api/schedule/progress/today?schedule_id=', () async {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/schedule/progress/today');
            expect(options.queryParameters['schedule_id'], 'schedule_123');
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {
                    'topic': 'Waves',
                    'subject': 'Physics',
                    'estimated_hours': 2.0,
                    'subtopics': ['Doppler Effect'],
                    'resources': ['NCERT Chapter 15'],
                    'goals': ['Understand frequency shift'],
                    'priority': 'high',
                  }
                ],
              ),
            );
          },
        ),
      );

      final items = await dataSource.getTodayEnrichment('schedule_123');
      expect(items.length, 1);
      expect(items.first.topic, 'Waves');
      expect(items.first.priority, 'high');
    });
  });
}
