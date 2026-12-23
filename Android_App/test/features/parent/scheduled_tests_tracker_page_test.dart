import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/exam_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/scheduled_tests_tracker_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/exam_providers.dart';
import 'package:eklavya_app/features/schedule/presentation/providers/schedule_providers.dart';
import 'package:eklavya_app/router/routes.dart';

class MockExamRepositoryForTracker implements ExamRepository {
  ApiResult<List<TestMetadata>> diagnosticTestsResult = const ApiSuccess([
    TestMetadata(
      testId: 'test_scheduled_001',
      examType: 'JEE_MAIN',
      studentId: 'child_123',
      generationDate: '2026-01-10T10:00:00Z',
      status: 'scheduled',
    ),
    TestMetadata(
      testId: 'test_completed_002',
      examType: 'NEET',
      studentId: 'child_123',
      generationDate: '2026-01-01T10:00:00Z',
      submissionDate: '2026-01-01T13:00:00Z',
      status: 'completed',
    ),
  ]);

  int getStudentDiagnosticTestsCallCount = 0;
  final List<String> queriedStudentIds = <String>[];

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    getStudentDiagnosticTestsCallCount++;
    queriedStudentIds.add(studentId);
    return diagnosticTestsResult;
  }

  @override
  Future<ApiResult<AvailableExamsResponse>> getAvailableExams() {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<ExamSelectionResponse?>> getExamPreferences({required String childId}) {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({required String parentId}) {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> updateExamPreferences({
    required String parentId,
    required String childId,
    required String examType,
    required Map<String, int> preferences,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<void>> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async {
    return const ApiSuccess(null);
  }
}

void main() {
  late MockExamRepositoryForTracker mockRepo;

  setUp(() {
    mockRepo = MockExamRepositoryForTracker();
  });

  Widget buildTestWidget({String childId = 'child_123'}) {
    return ProviderScope(
      overrides: [
        examRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp(
        home: ScheduledTestsTrackerPage(childId: childId),
      ),
    );
  }

  group('ScheduledTestsTrackerPage UI Tests', () {
    testWidgets('renders list of real diagnostic tests with status pills including scheduled',
        (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Verify titles and IDs
      expect(find.text('Scheduled Tests'), findsOneWidget);
      expect(find.text('JEE_MAIN Diagnostic Test'), findsOneWidget);
      expect(find.text('NEET Diagnostic Test'), findsOneWidget);
      expect(find.text('ID: test_scheduled_001'), findsOneWidget);
      expect(find.text('ID: test_completed_002'), findsOneWidget);

      // Verify status pills
      expect(find.text('Scheduled'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
    });

    testWidgets('tapping a test opens TestStatusDetailSheet with action buttons', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Tap the scheduled test
      await tester.tap(find.text('JEE_MAIN Diagnostic Test'));
      await tester.pumpAndSettle();

      // Detail bottom sheet should open
      expect(find.text('How the child starts this test'), findsOneWidget);
      expect(find.text('Test ID'), findsOneWidget);
      expect(find.text('test_scheduled_001'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);

      // Tap Close
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Now tap the completed test
      await tester.tap(find.text('NEET Diagnostic Test'));
      await tester.pumpAndSettle();

      // Detail bottom sheet for completed test should show "View results"
      expect(find.text('View results'), findsOneWidget);
      expect(find.text('test_completed_002'), findsOneWidget);
    });

    testWidgets('renders empty state when no tests are scheduled with CTA button', (tester) async {
      mockRepo.diagnosticTestsResult = const ApiSuccess([]);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('No Tests Scheduled Yet'), findsOneWidget);
      expect(find.text('Schedule Diagnostic Test'), findsOneWidget);
      expect(find.text('ID: test_scheduled_001'), findsNothing);
    });

    testWidgets('renders honest error state on 500 without crashing or fabricating mock tests',
        (tester) async {
      // Simulating backend 500 TypeError (Gap #4 / Gap #7)
      mockRepo.diagnosticTestsResult = const ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: 'Failed to retrieve metadata: string indices must be integers',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Honest error state is displayed
      expect(
        find.text('Failed to retrieve metadata: string indices must be integers'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);

      // No fake/mock test rows rendered
      expect(find.text('test_0'), findsNothing);
      expect(find.text('JEE_MAIN Diagnostic Test'), findsNothing);

      // Tap Retry triggers reload
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(mockRepo.getStudentDiagnosticTestsCallCount, 2);
    });

    testWidgets('Task 8.5: renders all tracker status pills, links completed test to parent results, and supports multi-child switch',
        (tester) async {
      mockRepo.diagnosticTestsResult = const ApiSuccess([
        TestMetadata(
          testId: 't_pending',
          examType: 'JEE_MAIN',
          studentId: 'child_123',
          status: 'pending',
        ),
        TestMetadata(
          testId: 't_inprog',
          examType: 'JEE_ADVANCED',
          studentId: 'child_123',
          status: 'in_progress',
        ),
        TestMetadata(
          testId: 't_completed',
          examType: 'NEET',
          studentId: 'child_123',
          status: 'completed',
        ),
        TestMetadata(
          testId: 't_expired',
          examType: 'MHT_CET',
          studentId: 'child_123',
          status: 'expired',
        ),
      ]);

      String? navigatedAnalyticsId;
      final router = GoRouter(
        initialLocation: AppRoutes.parentScheduledTracker,
        routes: [
          GoRoute(
            path: AppRoutes.parentScheduledTracker,
            builder: (context, state) =>
                const ScheduledTestsTrackerPage(childId: 'child_123'),
          ),
          GoRoute(
            path: AppRoutes.parentResults,
            builder: (context, state) {
              navigatedAnalyticsId = state.uri.queryParameters['analyticsId'];
              return Scaffold(body: Text('Results target: $navigatedAnalyticsId'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            examRepositoryProvider.overrideWithValue(mockRepo),
            parentLinkedChildrenProvider.overrideWith(
              (_) => const <Map<String, dynamic>>[
                <String, dynamic>{'child_id': 'child_123', 'name': 'Aarav'},
                <String, dynamic>{'child_id': 'child_456', 'name': 'Diya'},
              ],
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);

      // Multi-child switch refetches tracker tests for child_456
      await tester.tap(find.byKey(const ValueKey<String>('schedule_child_chip_child_456')));
      await tester.pumpAndSettle();
      expect(mockRepo.queriedStudentIds, containsAll(['child_123', 'child_456']));

      // Open completed test -> tap View results -> navigates to /parent/results?analyticsId=t_completed
      await tester.tap(find.text('NEET Diagnostic Test'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View results'));
      await tester.pumpAndSettle();

      expect(navigatedAnalyticsId, 't_completed');
      expect(find.text('Results target: t_completed'), findsOneWidget);
    });
  });
}
