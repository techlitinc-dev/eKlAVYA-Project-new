import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/exam_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/schedule_success_page.dart';
import 'package:eklavya_app/features/parent/presentation/pages/schedule_test_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/exam_providers.dart';

class MockExamRepository implements ExamRepository {
  ApiResult<AvailableExamsResponse> availableExamsResult = const ApiSuccess(
    AvailableExamsResponse(
      exams: [
        AvailableExam(
          examType: 'JEE_MAIN',
          examName: 'JEE Main',
          availableDates: ['2026-04-15', '2026-05-15'],
          subjects: ['Physics', 'Chemistry', 'Mathematics'],
        ),
        AvailableExam(
          examType: 'NEET',
          examName: 'NEET',
          availableDates: ['2026-05-05'],
          subjects: ['Physics', 'Chemistry', 'Biology'],
        ),
      ],
    ),
  );

  ApiResult<ExamSelectionResponse?> preferencesResult = const ApiSuccess(null);
  ApiResult<ExamSelectionResponse>? selectExamResult;
  ApiResult<ExamSelectionResponse>? updatePreferencesResult;

  int selectExamCallCount = 0;
  int updatePreferencesCallCount = 0;

  @override
  Future<ApiResult<AvailableExamsResponse>> getAvailableExams() async {
    return availableExamsResult;
  }

  @override
  Future<ApiResult<ExamSelectionResponse?>> getExamPreferences({required String childId}) async {
    return preferencesResult;
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) async {
    selectExamCallCount++;
    return selectExamResult ??
        ApiSuccess(
          ExamSelectionResponse(
            childId: childId,
            examType: request.examType,
            examDate: request.examDate,
            subjectPreferences: request.subjectPreferences,
            daysUntilExam: 148,
            diagnosticTestId: 'test_sched_123',
            createdAt: '2026-01-01T00:00:00Z',
          ),
        );
  }

  @override
  Future<ApiResult<void>> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async {
    return const ApiSuccess(null);
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> updateExamPreferences({
    required String parentId,
    required String childId,
    required String examType,
    required Map<String, int> preferences,
  }) async {
    updatePreferencesCallCount++;
    return updatePreferencesResult ??
        ApiSuccess(
          ExamSelectionResponse(
            childId: childId,
            examType: examType,
            examDate: '2026-04-15T00:00:00Z',
            subjectPreferences: preferences,
            daysUntilExam: 148,
            diagnosticTestId: 'test_sched_123',
            createdAt: '2026-01-01T00:00:00Z',
          ),
        );
  }

  @override
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({required String parentId}) async {
    return const ApiSuccess(
      OnboardingStatusResponse(
        preferencesCompleted: true,
        childProfileCompleted: true,
        examSelected: true,
        onboardingComplete: true,
      ),
    );
  }

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    return const ApiSuccess([]);
  }
}

class FakeSessionManager implements SessionManager {
  Session? _session = const Session(
    token: 'token_parent',
    refreshToken: 'refresh_parent',
    actorId: 'parent_abc',
    displayName: 'Parent User',
    isStudent: false,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_session);

  @override
  Session? get currentSession => _session;

  @override
  Role? get currentScope => Role.parent;

  @override
  Future<void> clear(Role role) async {
    _session = null;
  }

  @override
  Future<Session?> getSession(Role role) async => _session;

  @override
  Future<String> requireToken(Role role) async => 'token_parent';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {
    _session = session;
  }

  @override
  Future<void> saveSession(Role role, Session session) async {
    _session = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

void main() {
  late MockExamRepository mockRepo;
  late FakeSessionManager fakeSessionManager;

  setUp(() {
    mockRepo = MockExamRepository();
    fakeSessionManager = FakeSessionManager();
  });

  Widget buildTestWidget({String childId = 'child_xyz'}) {
    return ProviderScope(
      overrides: [
        examRepositoryProvider.overrideWithValue(mockRepo),
        sessionManagerProvider.overrideWithValue(fakeSessionManager),
      ],
      child: MaterialApp(
        home: ScheduleTestPage(childId: childId),
      ),
    );
  }

  group('ScheduleTestPage UI Tests', () {
    testWidgets('renders available exams from S1 with no hardcoded fallback', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Check S1 exams rendered
      expect(find.text('JEE Main'), findsWidgets);
      expect(find.text('NEET'), findsOneWidget);
      expect(find.text('1. Select Entrance Exam'), findsOneWidget);
      expect(find.text('2. Target Exam Date'), findsOneWidget);
      expect(find.text('3. Subject Weightages'), findsOneWidget);
    });

    testWidgets('renders honest error state when S1 fails without fake catalog', (tester) async {
      mockRepo.availableExamsResult = const ApiFailure(
        ApiError(
          code: 'SERVER_ERROR',
          message: 'Backend exam catalog unavailable',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Backend exam catalog unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('JEE Main'), findsNothing); // Never injects fake exam
    });

    testWidgets('switching exam resets incompatible subjects and updates weights', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Initially JEE_MAIN has Physics, Chemistry, Mathematics
      expect(find.text('Physics'), findsWidgets);
      expect(find.text('Chemistry'), findsWidgets);
      expect(find.text('Mathematics'), findsWidgets);
      expect(find.text('Biology'), findsNothing);

      // Tap NEET exam card
      await tester.tap(find.text('NEET'));
      await tester.pumpAndSettle();

      // Now NEET has Physics, Chemistry, Biology
      expect(find.text('Biology'), findsWidgets);
      expect(find.text('Mathematics'), findsNothing);
    });

    testWidgets('live weight status pill shows left, over, and total=100 correctly', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Initially balanced weights sum to 100%
      expect(find.text('Total: 100%'), findsOneWidget);

      final subButtons = find.byTooltip('Decrease 5%');
      final addButtons = find.byTooltip('Increase 5%');
      expect(subButtons, findsWidgets);
      expect(addButtons, findsWidgets);
      await tester.ensureVisible(subButtons.first);

      // Decrease by 5% -> 5% left
      await tester.tap(subButtons.first);
      await tester.pumpAndSettle();
      expect(find.text('5% left'), findsOneWidget);

      // Increase by 10% -> Over by 5%
      await tester.ensureVisible(addButtons.first);
      await tester.tap(addButtons.first);
      await tester.pump();
      await tester.tap(addButtons.first);
      await tester.pumpAndSettle();
      expect(find.text('Over by 5%'), findsOneWidget);

      // Decrease by 5% -> back to Total: 100%
      await tester.tap(subButtons.first);
      await tester.pumpAndSettle();
      expect(find.text('Total: 100%'), findsOneWidget);
    });

    testWidgets('existing selection (S3) loads edit mode and updates via S4', (tester) async {
      mockRepo.preferencesResult = const ApiSuccess(
        ExamSelectionResponse(
          childId: 'child_xyz',
          examType: 'JEE_MAIN',
          examDate: '2026-05-15T00:00:00Z',
          subjectPreferences: {
            'Physics': 40,
            'Chemistry': 30,
            'Mathematics': 30,
          },
          daysUntilExam: 178,
          diagnosticTestId: 'test_existing_001',
          createdAt: '2026-01-01T00:00:00Z',
        ),
      );

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Edit mode banner should be visible
      expect(
        find.text(
          'An exam has already been scheduled for this student. You can update subject focus preferences below.',
        ),
        findsOneWidget,
      );
      expect(find.text('Update Preferences'), findsOneWidget);

      // Weights are loaded from S3
      expect(find.text('Total: 100%'), findsOneWidget);
      expect(find.text('40%'), findsWidgets);

      // Submit update
      await tester.ensureVisible(find.text('Update Preferences'));
      await tester.tap(find.text('Update Preferences'));
      await tester.pumpAndSettle();

      // PUT was called, NOT POST
      expect(mockRepo.updatePreferencesCallCount, 1);
      expect(mockRepo.selectExamCallCount, 0);
    });
  });

  group('ScheduleSuccessPage UI Tests', () {
    testWidgets('renders all required confirmation fields from real response', (tester) async {
      const response = ExamSelectionResponse(
        childId: 'child_xyz',
        examType: 'JEE_MAIN',
        examDate: '2026-04-15T09:00:00Z',
        subjectPreferences: {
          'Physics': 35,
          'Chemistry': 30,
          'Mathematics': 35,
        },
        daysUntilExam: 148,
        diagnosticTestId: 'test_success_789',
        createdAt: '2026-01-01T00:00:00Z',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ScheduleSuccessPage(response: response),
        ),
      );
      await tester.pumpAndSettle();

      // Required exact text per text.md §9.1
      expect(find.textContaining('Your child can take this test from'), findsOneWidget);
      expect(find.text('180 minutes · 200 questions'), findsOneWidget);
      expect(find.text('test_success_789'), findsOneWidget);
      expect(find.text('148 days'), findsOneWidget);
      expect(find.text('View tests'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });
  });
}
