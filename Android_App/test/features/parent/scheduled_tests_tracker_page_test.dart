import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/exam_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/scheduled_tests_tracker_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/exam_providers.dart';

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

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    getStudentDiagnosticTestsCallCount++;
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
  });
}
