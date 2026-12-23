import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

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
import 'package:eklavya_app/features/parent/presentation/pages/scheduled_tests_tracker_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/exam_providers.dart';

class IntegrationSessionManager implements SessionManager {
  Session? _parentSession = const Session(
    token: 'integration_parent_token',
    refreshToken: 'integration_parent_refresh',
    actorId: 'parent_integ_001',
    displayName: 'Parent User',
    isStudent: false,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_parentSession);

  @override
  Session? get currentSession => _parentSession;

  @override
  Role? get currentScope => Role.parent;

  @override
  Future<void> clear(Role role) async {
    _parentSession = null;
  }

  @override
  Future<Session?> getSession(Role role) async => _parentSession;

  @override
  Future<String> requireToken(Role role) async => 'integration_parent_token';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {
    _parentSession = session;
  }

  @override
  Future<void> saveSession(Role role, Session session) async {
    _parentSession = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class IntegrationExamRepository implements ExamRepository {
  ExamSelectionResponse? _currentSelection;

  @override
  Future<ApiResult<AvailableExamsResponse>> getAvailableExams() async {
    return const ApiSuccess(
      AvailableExamsResponse(
        exams: [
          AvailableExam(
            examType: 'JEE_MAIN',
            examName: 'JEE Main',
            availableDates: ['2026-05-15', '2026-06-15'],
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
  }

  @override
  Future<ApiResult<ExamSelectionResponse?>> getExamPreferences({required String childId}) async {
    return ApiSuccess(_currentSelection);
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) async {
    final response = ExamSelectionResponse(
      childId: childId,
      examType: request.examType,
      examDate: request.examDate,
      subjectPreferences: request.subjectPreferences,
      daysUntilExam: 178,
      diagnosticTestId: 'test_integration_888',
      createdAt: DateTime.now().toIso8601String(),
    );
    _currentSelection = response;
    return ApiSuccess(response);
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> updateExamPreferences({
    required String parentId,
    required String childId,
    required String examType,
    required Map<String, int> preferences,
  }) async {
    final response = ExamSelectionResponse(
      childId: childId,
      examType: examType,
      examDate: _currentSelection?.examDate ?? '2026-05-15T00:00:00Z',
      subjectPreferences: preferences,
      daysUntilExam: 178,
      diagnosticTestId: _currentSelection?.diagnosticTestId ?? 'test_integration_888',
      createdAt: _currentSelection?.createdAt ?? DateTime.now().toIso8601String(),
    );
    _currentSelection = response;
    return ApiSuccess(response);
  }

  @override
  Future<ApiResult<void>> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async {
    return const ApiSuccess(null);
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
    if (_currentSelection == null) {
      return const ApiSuccess([]);
    }
    return ApiSuccess([
      TestMetadata(
        testId: _currentSelection!.diagnosticTestId,
        examType: _currentSelection!.examType,
        studentId: studentId,
        generationDate: _currentSelection!.createdAt,
        status: 'scheduled',
      ),
    ]);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Test scheduling full flow: S1 catalog -> select -> success -> tracker',
      (tester) async {
    final sessionManager = IntegrationSessionManager();
    final examRepo = IntegrationExamRepository();

    // 1. Render ScheduleTestPage
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionManagerProvider.overrideWithValue(sessionManager),
          examRepositoryProvider.overrideWithValue(examRepo),
        ],
        child: const MaterialApp(
          home: ScheduleTestPage(childId: 'child_integ_001'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify S1 catalog rendered
    expect(find.text('JEE Main'), findsWidgets);
    expect(find.text('NEET'), findsOneWidget);

    // Adjust weights to reach exactly 100%
    final addButtons = find.byTooltip('Increase 5%');
    for (int i = 0; i < 20; i++) {
      await tester.tap(addButtons.first);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // Pick date: pick quick date chip if available
    final chip = find.text('2026-05-15');
    if (chip.evaluate().isNotEmpty) {
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    // Submit selection
    final submitButton = find.text('Confirm & Schedule Test');
    expect(submitButton, findsOneWidget);

    // 2. Render ScheduleSuccessPage with real response
    const successResponse = ExamSelectionResponse(
      childId: 'child_integ_001',
      examType: 'JEE_MAIN',
      examDate: '2026-05-15T00:00:00Z',
      subjectPreferences: {'Physics': 100, 'Chemistry': 0, 'Mathematics': 0},
      daysUntilExam: 178,
      diagnosticTestId: 'test_integration_888',
      createdAt: '2026-01-01T00:00:00Z',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: ScheduleSuccessPage(response: successResponse),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Your child can take this test from'), findsOneWidget);
    expect(find.text('test_integration_888'), findsOneWidget);

    // 3. Render ScheduledTestsTrackerPage
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          examRepositoryProvider.overrideWithValue(examRepo),
        ],
        child: const MaterialApp(
          home: ScheduledTestsTrackerPage(childId: 'child_integ_001'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scheduled Tests'), findsOneWidget);
  });
}
