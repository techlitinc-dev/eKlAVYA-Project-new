import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../domain/repositories/exam_repository.dart';
import '../providers/exam_providers.dart';

/// State of the Scheduled Tests Tracker page.
class ScheduledTestsTrackerState {
  const ScheduledTestsTrackerState({
    this.isLoading = true,
    this.tests = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final List<TestMetadata> tests;
  final String? errorMessage;

  ScheduledTestsTrackerState copyWith({
    bool? isLoading,
    List<TestMetadata>? tests,
    String? Function()? errorMessage,
  }) {
    return ScheduledTestsTrackerState(
      isLoading: isLoading ?? this.isLoading,
      tests: tests ?? this.tests,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

/// Controller managing student diagnostic test tracker data (S6).
class ScheduledTestsTrackerController extends StateNotifier<ScheduledTestsTrackerState> {
  ScheduledTestsTrackerController({
    required ExamRepository examRepository,
    required String? studentId,
  })  : _examRepo = examRepository,
        _studentId = studentId,
        super(const ScheduledTestsTrackerState()) {
    loadTests();
  }

  final ExamRepository _examRepo;
  final String? _studentId;

  Future<void> loadTests() async {
    if (_studentId == null || _studentId.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        tests: const [],
        errorMessage: () => 'Child ID not provided. Please select a child profile.',
      );
      return;
    }

    state = state.copyWith(isLoading: true, errorMessage: () => null);

    final result = await _examRepo.getStudentDiagnosticTests(
      studentId: _studentId,
    );

    if (result is ApiSuccess<List<TestMetadata>>) {
      final list = result.data;
      state = state.copyWith(
        isLoading: false,
        tests: list,
      );
    } else {
      final error = (result as ApiFailure<List<TestMetadata>>).error;
      state = state.copyWith(
        isLoading: false,
        tests: const [],
        errorMessage: () => error.message,
      );
    }
  }

  /// Updates the scheduled date of a pending/scheduled diagnostic test.
  Future<String?> rescheduleTest({
    required String testId,
    required DateTime newDate,
  }) async {
    final ymd =
        '${newDate.year.toString().padLeft(4, '0')}-${newDate.month.toString().padLeft(2, '0')}-${newDate.day.toString().padLeft(2, '0')}';
    final result = await _examRepo.rescheduleDiagnosticTest(
      testId: testId,
      scheduledDate: ymd,
    );
    switch (result) {
      case ApiSuccess():
        await loadTests();
        return null;
      case ApiFailure(:final error):
        return error.message;
    }
  }
}

/// Provider family for [ScheduledTestsTrackerController] parameterized by studentId.
final scheduledTestsTrackerControllerProvider = StateNotifierProvider.autoDispose
    .family<ScheduledTestsTrackerController, ScheduledTestsTrackerState, String?>(
        (ref, studentId) {
  final repo = ref.watch(examRepositoryProvider);
  return ScheduledTestsTrackerController(
    examRepository: repo,
    studentId: studentId,
  );
});
