import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/schedule/data/datasources/schedule_local_data_source.dart';
import 'package:eklavya_app/features/schedule/data/datasources/schedule_remote_data_source.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';
import 'package:eklavya_app/features/schedule/data/repositories/schedule_repository_impl.dart';
import 'package:eklavya_app/features/schedule/domain/models/schedule_models.dart';
import 'package:eklavya_app/features/schedule/domain/repositories/schedule_repository.dart';
import 'package:eklavya_app/features/schedule/presentation/controllers/child_schedule_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestSessionManager implements SessionManager {
  _TestSessionManager({this.childToken = 'child_tok'});

  String childToken;
  final String parentToken = 'parent_tok';

  @override
  Role? get currentScope => Role.child;

  @override
  Session? get currentSession => const Session(
        token: 'child_tok',
        refreshToken: 'ref',
        actorId: 'child_1',
        displayName: 'Aarav',
        isStudent: true,
        obtainedAtEpochMs: 0,
        expiresInSeconds: 3600,
      );

  @override
  Future<String> requireToken(Role role) async {
    if (role == Role.parent) {
      if (parentToken.isEmpty) throw const NoSessionException(Role.parent);
      return parentToken;
    }
    if (childToken.isEmpty) throw const NoSessionException(Role.child);
    return childToken;
  }

  @override
  Stream<Session?> get activeSession => Stream.value(currentSession);

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => currentSession;

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  }) async {}
}

class _InMemoryScheduleLocal implements ScheduleLocalDataSource {
  final Map<String, Schedule> _store = {};

  @override
  Future<void> clearLastSchedule(String studentId) async => _store.remove(studentId);

  @override
  Future<Schedule?> getLastSchedule(String studentId) async => _store[studentId];

  @override
  Future<void> saveLastSchedule(String studentId, Schedule schedule) async {
    _store[studentId] = schedule;
  }
}

class _FakeChildScheduleRepo implements ChildScheduleRepository {
  Schedule? activeSchedule;
  ApiError? activeScheduleError;
  ProgressSummary summary = const ProgressSummary(daysCompleted: 1, totalDays: 5);
  ApiError? summaryError;
  ApiError? todayError;
  List<DueRevisionItem> dueRevisions = const [];
  ApiError? dueRevisionsError;

  Completer<ApiResult<ProgressUpdate>>? pendingProgressCompleter;
  ApiError? progressError;
  ApiError? markRevisionError;

  @override
  Future<ApiResult<Schedule?>> getActiveSchedule(String studentId) async {
    if (activeScheduleError != null) return ApiFailure(activeScheduleError!);
    return ApiSuccess(activeSchedule);
  }

  @override
  Future<ApiResult<ProgressSummary>> getProgressSummary(String scheduleId) async {
    if (summaryError != null) return ApiFailure(summaryError!);
    return ApiSuccess(summary);
  }

  @override
  Future<ApiResult<List<TodayTopicItem>>> getTodayEnrichment(String scheduleId) async {
    if (todayError != null) return ApiFailure(todayError!);
    return const ApiSuccess<List<TodayTopicItem>>(<TodayTopicItem>[]);
  }

  @override
  Future<ApiResult<List<DueRevisionItem>>> getDueRevisions(String studentId) async {
    if (dueRevisionsError != null) return ApiFailure(dueRevisionsError!);
    return ApiSuccess(dueRevisions);
  }

  @override
  Future<ApiResult<ProgressUpdate>> updateProgress(ProgressUpdate update) async {
    if (pendingProgressCompleter != null) {
      return pendingProgressCompleter!.future;
    }
    if (progressError != null) return ApiFailure(progressError!);
    return ApiSuccess(update);
  }

  @override
  Future<ApiResult<void>> markRevisionComplete({
    required String studentId,
    required String topicId,
  }) async {
    if (markRevisionError != null) return ApiFailure(markRevisionError!);
    return const ApiSuccess<void>(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Schedule domain models & DTO normalization (Task 8.2)', () {
    test('StudySchedule.fromDto maps DayPlan, ScheduleTask types, statuses, and source', () {
      const dto = Schedule(
        scheduleId: 'sch_82',
        studentId: 'child_1',
        analyticsId: 'an_1',
        examType: 'JEE_MAIN',
        examDate: '2026-05-01',
        generatedDate: '2026-12-18T08:00:00Z',
        totalDays: 3,
        dailyStudyHours: 4.0,
        source: 'fallback',
        revisionDays: [2],
        practiceTestDays: [3],
        days: [
          ScheduleDay(
            dayNumber: 1,
            scheduleDate: '2026-12-19',
            totalHours: 2.5,
            completed: true,
            completionPercentage: 100.0,
            topics: [
              DailyTopic(
                topic: 'Electrostatics',
                subject: 'Physics',
                priority: 'HIGH',
                estimatedHours: 2.5,
              ),
            ],
          ),
          ScheduleDay(
            dayNumber: 2,
            scheduleDate: '2026-12-20',
            totalHours: 1.5,
            completed: false,
            completionPercentage: 40.0,
            topics: [
              DailyTopic(
                topic: 'Chemical Bonding',
                subject: 'Chemistry',
                priority: 'MEDIUM',
                estimatedHours: 1.5,
              ),
            ],
          ),
          ScheduleDay(
            dayNumber: 3,
            scheduleDate: '2026-12-21',
            totalHours: 3.0,
            completed: false,
            completionPercentage: 0.0,
            topics: [
              DailyTopic(
                topic: 'Calculus Mock',
                subject: 'Mathematics',
                priority: 'LOW',
                estimatedHours: 3.0,
              ),
            ],
          ),
        ],
      );

      final domain = StudySchedule.fromDto(dto);
      expect(domain.scheduleId, 'sch_82');
      expect(domain.exam, 'JEE_MAIN');
      expect(domain.startDate, '2026-12-19');
      expect(domain.daysTotal, 3);
      expect(domain.source, 'fallback');
      expect(domain.days.length, 3);

      expect(domain.days[0].tasks.first.type, ScheduleTaskType.study);
      expect(domain.days[0].tasks.first.status, ScheduleTaskStatus.completed);
      expect(domain.days[0].tasks.first.durationMinutes, 150);

      expect(domain.days[1].tasks.first.type, ScheduleTaskType.revision);
      expect(domain.days[1].tasks.first.status, ScheduleTaskStatus.inProgress);

      expect(domain.days[2].tasks.first.type, ScheduleTaskType.practice);
      expect(domain.days[2].tasks.first.status, ScheduleTaskStatus.pending);
    });

    test('TopicMaterialBundle.fromJson decodes all 4 material kinds and honors resume_material_id', () {
      final bundle = TopicMaterialBundle.fromJson(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'exam_type': 'JEE_MAIN',
          'subject': 'Physics',
          'topic': 'Optics',
          'resume_material_id': 'mat_vid_1',
          'progress': <String, dynamic>{
            'completed_material_ids': <String>['mat_pdf_1'],
            'completed_count': 1,
            'total_count': 4,
            'percent': 25.0,
          },
          'materials': <String, dynamic>{
            'ncert': <Map<String, dynamic>>[
              <String, dynamic>{
                'material_id': 'mat_pdf_1',
                'material_type': 'ncert_textbook',
                'title': 'NCERT Optics PDF',
                'source_url': 'https://example.org/optics.pdf',
              },
            ],
            'video': <Map<String, dynamic>>[
              <String, dynamic>{
                'material_id': 'mat_vid_1',
                'material_type': 'video',
                'title': 'Ray Optics Lecture',
                'source_url': 'https://youtube.com/watch?v=abcdef12345',
                'duration_min': 22,
              },
            ],
            'notes': <Map<String, dynamic>>[
              <String, dynamic>{
                'material_id': 'mat_notes_1',
                'material_type': 'notes',
                'title': 'Lens Maker Formula Notes',
                'content': r'# Snell Law' '\n' r'$n_1 \sin i = n_2 \sin r$',
              },
            ],
            'practice': <Map<String, dynamic>>[
              <String, dynamic>{
                'material_id': 'mat_prac_1',
                'material_type': 'practice',
                'title': 'Optics Drill Set',
              },
            ],
          },
          'practice_sets': <Map<String, dynamic>>[
            <String, dynamic>{
              'set_id': 'set_opt_1',
              'title': 'Optics Quick Check',
              'question_count': 1,
              'original_questions': <Map<String, dynamic>>[
                <String, dynamic>{
                  'question_id': 'q_1',
                  'question_html': 'Focal length of plane mirror?',
                  'question_type': 'MCQ',
                  'options': <Map<String, dynamic>>[
                    <String, dynamic>{'key': 'A', 'html': 'Infinity'},
                  ],
                },
              ],
            },
          ],
        },
      });

      expect(bundle.materials.length, 4);
      expect(bundle.materials.map((m) => m.kind).toSet(), {
        StudyMaterialKind.pdf,
        StudyMaterialKind.video,
        StudyMaterialKind.notes,
        StudyMaterialKind.practice,
      });
      final pdf = bundle.materials.firstWhere((m) => m.materialId == 'mat_pdf_1');
      final vid = bundle.materials.firstWhere((m) => m.materialId == 'mat_vid_1');
      final notes = bundle.materials.firstWhere((m) => m.materialId == 'mat_notes_1');
      expect(pdf.completed, isTrue);
      expect(vid.resumeFrom, 'mat_vid_1');
      expect(notes.resolvedContent, contains('Snell Law'));
      expect(bundle.practiceSets.single.setId, 'set_opt_1');
      expect(bundle.practiceSets.single.allQuestions.single.questionId, 'q_1');
    });
  });

  group('ScheduleRemoteDataSource & Repository Task 8.2 endpoints', () {
    test('resolveStudyMaterials, trackProgress, submitPractice, getDueRevisions, and regenerate reason work end-to-end', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
      final recordedRequests = <String>[];

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            recordedRequests.add('${options.method} ${options.path}');
            if (options.path == '/api/study-materials/resolve') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{
                    'success': true,
                    'data': <String, dynamic>{
                      'exam_type': 'JEE_MAIN',
                      'subject': 'Physics',
                      'topic': 'Kinematics',
                      'materials': <String, dynamic>{
                        'notes': <Map<String, dynamic>>[
                          <String, dynamic>{
                            'material_id': 'm_kin_1',
                            'material_type': 'notes',
                            'title': 'Equations of Motion',
                          },
                        ],
                      },
                    },
                  },
                ),
              );
            }
            if (options.path == '/api/study-materials/progress') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{'success': true, 'data': <String, dynamic>{}},
                ),
              );
            }
            if (options.path == '/api/study-materials/practice/set_1/submit') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{
                    'success': true,
                    'data': <String, dynamic>{
                      'set_id': 'set_1',
                      'total': 2,
                      'correct': 2,
                      'score_percent': 100.0,
                    },
                  },
                ),
              );
            }
            if (options.path == '/api/student/revision/due') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <Map<String, dynamic>>[
                    <String, dynamic>{
                      'topic_id': 'rev_1',
                      'topic_name': 'Thermodynamics',
                      'subject': 'Physics',
                      'last_studied': '2026-12-10',
                      'due_date': '2026-12-18',
                      'priority': 'high',
                      'estimated_time': 1.5,
                    },
                  ],
                ),
              );
            }
            if (options.path == '/api/student/revision/mark-complete/rev_1') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{'success': true},
                ),
              );
            }
            if (options.path == '/api/schedule/sch_1/regenerate') {
              final body = options.data as Map<String, dynamic>;
              expect(body['reason'], 'MISSED_SESSION');
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: <String, dynamic>{
                    'schedule_id': 'sch_1',
                    'student_id': 'child_1',
                    'analytics_id': 'an_1',
                    'exam_type': 'JEE_MAIN',
                    'exam_date': '2027-04-15',
                    'generated_date': '2026-12-18T10:00:00Z',
                    'total_days': 30,
                    'daily_study_hours': 4.0,
                    'status': 'active',
                    'source': 'gemini',
                  },
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );

      final repo = ScheduleRepositoryImpl(
        remoteDataSource: ScheduleRemoteDataSourceImpl(dio: dio),
        localDataSource: _InMemoryScheduleLocal(),
        sessionManager: _TestSessionManager(),
      );

      final matRes = await repo.resolveStudyMaterials(
        examType: 'JEE_MAIN',
        subject: 'Physics',
        topic: 'Kinematics',
        studentId: 'child_1',
      );
      expect(matRes, isA<ApiSuccess<TopicMaterialBundle>>());
      expect((matRes as ApiSuccess<TopicMaterialBundle>).data.materials.single.materialId, 'm_kin_1');

      final trackRes = await repo.trackStudyMaterialProgress(
        studentId: 'child_1',
        materialId: 'm_kin_1',
        action: 'complete',
      );
      expect(trackRes, isA<ApiSuccess<void>>());

      final gradeRes = await repo.submitStudyMaterialPractice(
        setId: 'set_1',
        answers: const {'q1': 'A', 'q2': 'B'},
      );
      expect((gradeRes as ApiSuccess<MaterialPracticeGrade>).data.scorePercent, 100.0);

      final dueRes = await repo.getDueRevisions('child_1');
      expect((dueRes as ApiSuccess<List<DueRevisionItem>>).data.single.topicId, 'rev_1');

      final completeRes = await repo.markRevisionComplete(
        studentId: 'child_1',
        topicId: 'rev_1',
      );
      expect(completeRes, isA<ApiSuccess<void>>());

      final regenRes = await repo.regenerateSchedule(
        'sch_1',
        4,
        reason: 'MISSED_SESSION',
      );
      expect((regenRes as ApiSuccess<Schedule>).data.source, 'gemini');
      expect(recordedRequests, [
        'GET /api/study-materials/resolve',
        'POST /api/study-materials/progress',
        'POST /api/study-materials/practice/set_1/submit',
        'GET /api/student/revision/due',
        'POST /api/student/revision/mark-complete/rev_1',
        'POST /api/schedule/sch_1/regenerate',
      ]);
    });

    test('child mutations return UNAUTHORIZED ApiFailure when child session token is missing', () async {
      final repo = ScheduleRepositoryImpl(
        remoteDataSource: ScheduleRemoteDataSourceImpl(dio: Dio()),
        localDataSource: _InMemoryScheduleLocal(),
        sessionManager: _TestSessionManager(childToken: ''),
      );

      final res = await repo.markRevisionComplete(
        studentId: 'child_1',
        topicId: 'rev_1',
      );
      expect(res, isA<ApiFailure<void>>());
      expect((res as ApiFailure<void>).error.code, 'UNAUTHORIZED');
    });
  });

  group('ChildScheduleController section states & optimistic rollback (Task 8.2)', () {
    const initialSchedule = Schedule(
      scheduleId: 'sch_opt_1',
      studentId: 'child_1',
      analyticsId: 'an_1',
      examType: 'JEE_MAIN',
      examDate: '2026-05-01',
      generatedDate: '2026-12-18',
      totalDays: 5,
      dailyStudyHours: 4.0,
      days: [
        ScheduleDay(
          dayNumber: 1,
          scheduleDate: '2026-12-18',
          totalHours: 4.0,
          completed: false,
          completionPercentage: 0.0,
          topics: [
            DailyTopic(
              topic: 'Electrostatics',
              subject: 'Physics',
              priority: 'HIGH',
              estimatedHours: 2.0,
            ),
          ],
        ),
      ],
    );

    test('distinguishes per-section errors without hiding schedule content', () async {
      final repo = _FakeChildScheduleRepo()
        ..activeSchedule = initialSchedule
        ..dueRevisionsError = const ApiError(
          code: 'SERVER_ERROR',
          message: 'Revision service unavailable',
          httpStatus: 500,
          type: ApiErrorType.server,
        );

      final controller = ChildScheduleController(
        repository: repo,
        studentId: 'child_1',
      );

      await controller.loadSchedule();

      expect(controller.state.scheduleSection.hasContent, isTrue);
      expect(controller.state.scheduleSection.data?.scheduleId, 'sch_opt_1');
      expect(controller.state.summarySection.hasContent, isTrue);
      expect(controller.state.dueRevisionsSection.hasError, isTrue);
      expect(
        controller.state.dueRevisionsSection.errorMessage,
        'Revision service unavailable',
      );
    });

    test('updateDayProgressOptimistic applies immediately and rolls back on ApiFailure', () async {
      final repo = _FakeChildScheduleRepo()
        ..activeSchedule = initialSchedule
        ..pendingProgressCompleter = Completer<ApiResult<ProgressUpdate>>();

      final controller = ChildScheduleController(
        repository: repo,
        studentId: 'child_1',
      );
      await controller.loadSchedule();

      expect(controller.state.scheduleDto!.days.first.completed, isFalse);

      final future = controller.updateDayProgressOptimistic(
        const ProgressUpdate(
          scheduleId: 'sch_opt_1',
          dayNumber: 1,
          updateDate: '2026-12-18',
          status: 'completed',
          completionPercentage: 100.0,
        ),
      );

      // Immediately updated optimistically before network completes
      expect(controller.state.scheduleDto!.days.first.completed, isTrue);
      expect(controller.state.scheduleDto!.days.first.completionPercentage, 100.0);
      expect(controller.state.isSubmittingProgress, isTrue);

      // Reject server call -> must roll back to pre-mutation snapshot!
      repo.pendingProgressCompleter!.complete(
        const ApiFailure<ProgressUpdate>(
          ApiError(
            code: 'SERVER_ERROR',
            message: 'Progress save failed',
            httpStatus: 500,
            type: ApiErrorType.server,
          ),
        ),
      );

      final ok = await future;
      expect(ok, isFalse);
      expect(controller.state.isSubmittingProgress, isFalse);
      expect(controller.state.scheduleDto!.days.first.completed, isFalse);
      expect(controller.state.scheduleDto!.days.first.completionPercentage, 0.0);
      expect(controller.state.actionError, 'Progress save failed');
    });

    test('markDueRevisionCompleteOptimistic rolls back due-revision list on ApiFailure', () async {
      final repo = _FakeChildScheduleRepo()
        ..activeSchedule = initialSchedule
        ..dueRevisions = const [
          DueRevisionItem(
            topicId: 'rev_1',
            topicName: 'Optics',
            subject: 'Physics',
            lastStudied: '2026-12-10',
            dueDate: '2026-12-18',
            priority: 'high',
            estimatedTimeHours: 1.0,
          ),
        ]
        ..markRevisionError = const ApiError(
          code: 'NETWORK_UNAVAILABLE',
          message: 'Offline',
          httpStatus: 0,
          type: ApiErrorType.network,
        );

      final controller = ChildScheduleController(
        repository: repo,
        studentId: 'child_1',
      );
      await controller.loadSchedule();
      expect(controller.state.dueRevisionsSection.data?.length, 1);

      final ok = await controller.markDueRevisionCompleteOptimistic('rev_1');
      expect(ok, isFalse);
      expect(controller.state.dueRevisionsSection.data?.length, 1);
      expect(controller.state.dueRevisionsSection.data?.first.topicId, 'rev_1');
      expect(controller.state.actionError, 'Offline');
    });
  });
}
