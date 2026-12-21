import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/schedule/data/datasources/schedule_local_data_source.dart';
import 'package:eklavya_app/features/schedule/data/datasources/schedule_remote_data_source.dart';
import 'package:eklavya_app/features/schedule/data/dto/schedule_dtos.dart';
import 'package:eklavya_app/features/schedule/data/repositories/schedule_repository_impl.dart';
import 'package:eklavya_app/features/schedule/domain/models/schedule_models.dart';

class FakeSessionManager implements SessionManager {
  String parentToken = 'parent_bearer_jwt_123';
  String childToken = 'child_bearer_jwt_456';
  Role? activeScope = Role.parent;
  Session? activeSessionSnapshot = const Session(
    token: 'parent_bearer_jwt_123',
    refreshToken: 'parent_ref_123',
    actorId: 'parent_id',
    displayName: 'Parent User',
    isStudent: false,
    obtainedAtEpochMs: 1000,
    expiresInSeconds: 3600,
  );

  @override
  Role? get currentScope => activeScope;

  @override
  Session? get currentSession => activeSessionSnapshot;

  @override
  Future<String> requireToken(Role role) async {
    if (role == Role.parent) {
      if (parentToken.isEmpty) throw const NoSessionException(Role.parent);
      return parentToken;
    } else {
      if (childToken.isEmpty) throw const NoSessionException(Role.child);
      return childToken;
    }
  }

  @override
  Stream<Session?> get activeSession => Stream.value(activeSessionSnapshot);

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => activeSessionSnapshot;

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {
    activeScope = role;
  }

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class FakeScheduleRemoteDataSource implements ScheduleRemoteDataSource {
  String? lastPassedAuthToken;
  String? lastCalledEndpoint;

  Schedule testSchedule = const Schedule(
    scheduleId: 'sched_repo_test',
    studentId: 'child_student_id',
    analyticsId: 'analytics_test_id',
    examType: 'JEE_MAIN',
    examDate: '2027-04-15',
    generatedDate: '2026-11-17T12:00:00Z',
    totalDays: 100,
    dailyStudyHours: 4.0,
    status: 'active',
  );

  DioException? errorToThrow;

  @override
  Future<Schedule> generateSchedule(ScheduleRequest request, {String? authToken}) async {
    lastCalledEndpoint = 'generate';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return testSchedule;
  }

  @override
  Future<Schedule> getSchedule(String scheduleId, {String? authToken}) async {
    lastCalledEndpoint = 'getSchedule';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return testSchedule;
  }

  @override
  Future<Schedule?> getActiveSchedule(
    String studentId, {
    String statusFilter = 'active',
    String? authToken,
  }) async {
    lastCalledEndpoint = 'getActiveSchedule';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return testSchedule;
  }

  @override
  Future<List<Schedule>> getStudentHistory(
    String studentId, {
    int limit = 10,
    String? authToken,
  }) async {
    lastCalledEndpoint = 'getStudentHistory';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return [testSchedule];
  }

  @override
  Future<Schedule> regenerateSchedule(
    String scheduleId,
    RegenerateRequest request, {
    String? authToken,
  }) async {
    lastCalledEndpoint = 'regenerate';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return testSchedule;
  }

  @override
  Future<Schedule> updateSchedule(
    String scheduleId,
    UpdateScheduleRequest request, {
    String? authToken,
  }) async {
    lastCalledEndpoint = 'update';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return testSchedule;
  }

  @override
  Future<ProgressUpdate> updateProgress(ProgressUpdate request, {String? authToken}) async {
    lastCalledEndpoint = 'updateProgress';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return request;
  }

  @override
  Future<ProgressSummary> getProgressSummary(String scheduleId, {String? authToken}) async {
    lastCalledEndpoint = 'getProgressSummary';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return const ProgressSummary(totalDays: 100, daysCompleted: 10);
  }

  @override
  Future<List<TodayTopicItem>> getTodayEnrichment(String scheduleId, {String? authToken}) async {
    lastCalledEndpoint = 'getTodayEnrichment';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return const [TodayTopicItem(topic: 'Electrostatics', subject: 'Physics', estimatedHours: 2.0)];
  }

  @override
  Future<ScheduleGenerationStatus> getGenerationStatus(
    String scheduleOrJobId, {
    String? authToken,
  }) async {
    lastCalledEndpoint = 'getGenerationStatus';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return ScheduleGenerationStatus(status: 'completed', schedule: testSchedule);
  }

  @override
  Future<TopicMaterialBundle> resolveStudyMaterials({
    required String examType,
    required String subject,
    required String topic,
    List<String> subtopics = const [],
    String? studentId,
    String? authToken,
  }) async {
    lastCalledEndpoint = 'resolveStudyMaterials';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return TopicMaterialBundle(
      examType: examType,
      subject: subject,
      topic: topic,
      resumeMaterialId: 'mat_1',
      materials: const [
        StudyMaterial(
          materialId: 'mat_1',
          kind: StudyMaterialKind.notes,
          title: 'Quick Notes',
          resolvedContent: '# Formula',
          resumeFrom: 'mat_1',
        ),
      ],
    );
  }

  @override
  Future<void> trackStudyMaterialProgress({
    required String studentId,
    required String materialId,
    required String action,
    int timeSpentMin = 0,
    String? authToken,
  }) async {
    lastCalledEndpoint = 'trackStudyMaterialProgress';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
  }

  @override
  Future<MaterialPracticeGrade> submitStudyMaterialPractice({
    required String setId,
    required Map<String, String> answers,
    String? authToken,
  }) async {
    lastCalledEndpoint = 'submitStudyMaterialPractice';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return MaterialPracticeGrade(
      setId: setId,
      total: answers.length,
      correct: answers.length,
      scorePercent: 100.0,
    );
  }

  @override
  Future<List<DueRevisionItem>> getDueRevisions(
    String studentId, {
    String? authToken,
  }) async {
    lastCalledEndpoint = 'getDueRevisions';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
    return const [
      DueRevisionItem(
        topicId: 'top_1',
        topicName: 'Gauss Law',
        subject: 'Physics',
        lastStudied: '2026-12-10',
        dueDate: '2026-12-18',
        priority: 'high',
        estimatedTimeHours: 1.5,
      ),
    ];
  }

  @override
  Future<void> markRevisionComplete({
    required String studentId,
    required String topicId,
    String? authToken,
  }) async {
    lastCalledEndpoint = 'markRevisionComplete';
    lastPassedAuthToken = authToken;
    if (errorToThrow != null) throw errorToThrow!;
  }
}

class FakeScheduleLocalDataSource implements ScheduleLocalDataSource {
  final Map<String, Schedule> _cache = {};

  @override
  Future<void> clearLastSchedule(String studentId) async {
    _cache.remove(studentId);
  }

  @override
  Future<Schedule?> getLastSchedule(String studentId) async {
    return _cache[studentId];
  }

  @override
  Future<void> saveLastSchedule(String studentId, Schedule schedule) async {
    _cache[studentId] = schedule;
  }
}

void main() {
  late FakeScheduleRemoteDataSource fakeRemote;
  late FakeScheduleLocalDataSource fakeLocal;
  late FakeSessionManager fakeSessionManager;
  late ScheduleRepositoryImpl repository;

  setUp(() {
    fakeRemote = FakeScheduleRemoteDataSource();
    fakeLocal = FakeScheduleLocalDataSource();
    fakeSessionManager = FakeSessionManager();
    repository = ScheduleRepositoryImpl(
      remoteDataSource: fakeRemote,
      localDataSource: fakeLocal,
      sessionManager: fakeSessionManager,
    );
  });

  group('ScheduleRepository Role Scoping & Operations Tests', () {
    test('generateSchedule strictly uses Role.parent Bearer token and caches on success', () async {
      const request = ScheduleRequest(
        studentId: 'child_123',
        analyticsId: 'analytics_456',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
      );

      final result = await repository.generateSchedule(request);
      expect(result, isA<ApiSuccess<Schedule>>());
      expect(fakeRemote.lastCalledEndpoint, 'generate');
      expect(fakeRemote.lastPassedAuthToken, 'parent_bearer_jwt_123');

      // Check local cache updated
      final cached = await fakeLocal.getLastSchedule('child_student_id');
      expect(cached, isNotNull);
      expect(cached!.scheduleId, 'sched_repo_test');
    });

    test('updateProgress strictly uses Role.child Bearer token (no cross-role token)', () async {
      const update = ProgressUpdate(
        scheduleId: 'sched_repo_test',
        dayNumber: 1,
        updateDate: '2026-11-17',
        status: 'completed',
      );

      final result = await repository.updateProgress(update);
      expect(result, isA<ApiSuccess<ProgressUpdate>>());
      expect(fakeRemote.lastCalledEndpoint, 'updateProgress');
      expect(fakeRemote.lastPassedAuthToken, 'child_bearer_jwt_456');
      expect(fakeRemote.lastPassedAuthToken, isNot('parent_bearer_jwt_123'));
    });

    test('regenerateSchedule uses Role.parent token and updates cache', () async {
      final result = await repository.regenerateSchedule('sched_repo_test', 5);
      expect(result, isA<ApiSuccess<Schedule>>());
      expect(fakeRemote.lastCalledEndpoint, 'regenerate');
      expect(fakeRemote.lastPassedAuthToken, 'parent_bearer_jwt_123');
    });

    test('updateSchedule uses Role.parent token', () async {
      final result = await repository.updateSchedule(
        'sched_repo_test',
        {'status': 'completed'},
      );
      expect(result, isA<ApiSuccess<Schedule>>());
      expect(fakeRemote.lastCalledEndpoint, 'update');
      expect(fakeRemote.lastPassedAuthToken, 'parent_bearer_jwt_123');
    });

    test('getStudentHistory uses Role.parent token', () async {
      final result = await repository.getStudentHistory('child_123', limit: 10);
      expect(result, isA<ApiSuccess<List<Schedule>>>());
      expect(fakeRemote.lastCalledEndpoint, 'getStudentHistory');
      expect(fakeRemote.lastPassedAuthToken, 'parent_bearer_jwt_123');
    });

    test('gap #6 404 error from generateSchedule maps to ApiFailure with 404 status', () async {
      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/schedule/generate'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/schedule/generate'),
          statusCode: 404,
          data: {'detail': 'Analytics not found: analytics_xyz'},
        ),
        type: DioExceptionType.badResponse,
      );

      const request = ScheduleRequest(
        studentId: 'child_123',
        analyticsId: 'analytics_xyz',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
      );

      final result = await repository.generateSchedule(request);
      expect(result, isA<ApiFailure<Schedule>>());
      final err = (result as ApiFailure<Schedule>).error;
      expect(err.httpStatus, 404);
      expect(err.message, contains('Analytics not found'));
    });

    test('unauthenticated parent generates 401 ApiFailure without sending network call', () async {
      fakeSessionManager.parentToken = '';

      const request = ScheduleRequest(
        studentId: 'child_123',
        analyticsId: 'analytics_xyz',
        examType: 'JEE_MAIN',
        examDate: '2027-04-15',
      );

      final result = await repository.generateSchedule(request);
      expect(result, isA<ApiFailure<Schedule>>());
      final err = (result as ApiFailure<Schedule>).error;
      expect(err.httpStatus, 401);
      expect(fakeRemote.lastCalledEndpoint, isNull);
    });

    test('today enrichment failure maps to ApiFailure without throwing', () async {
      fakeRemote.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/schedule/progress/today'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/schedule/progress/today'),
          statusCode: 500,
          data: {'detail': 'Internal server error in topic subject access'},
        ),
        type: DioExceptionType.badResponse,
      );

      final result = await repository.getTodayEnrichment('sched_repo_test');
      expect(result, isA<ApiFailure<List<TodayTopicItem>>>());
    });
  });
}
