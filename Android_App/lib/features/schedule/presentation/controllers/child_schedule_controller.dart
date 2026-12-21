import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../data/dto/schedule_dtos.dart';
import '../../domain/models/schedule_models.dart';
import '../../domain/repositories/schedule_repository.dart';

/// Distinct lifecycle state for an independent UI section (`GAP-043`).
enum SectionPhase { initial, loading, content, error }

/// Immutable container distinguishing `loading` / `content` / `error` per section.
@immutable
class ScheduleSectionState<T> {
  const ScheduleSectionState({
    this.phase = SectionPhase.initial,
    this.data,
    this.errorMessage,
  });

  final SectionPhase phase;
  final T? data;
  final String? errorMessage;

  bool get isLoading => phase == SectionPhase.loading;
  bool get hasContent => phase == SectionPhase.content;
  bool get hasError => phase == SectionPhase.error;

  ScheduleSectionState<T> toLoading({bool preserveData = false}) =>
      ScheduleSectionState<T>(
        phase: SectionPhase.loading,
        data: preserveData ? data : null,
      );

  ScheduleSectionState<T> toContent(T value) => ScheduleSectionState<T>(
        phase: SectionPhase.content,
        data: value,
      );

  ScheduleSectionState<T> toError(String message, {bool preserveData = false}) =>
      ScheduleSectionState<T>(
        phase: SectionPhase.error,
        data: preserveData ? data : null,
        errorMessage: message,
      );
}

/// Immutable section-isolated state for Child Schedule screens (Task 8.2 / 8.3).
@immutable
class ChildScheduleState {
  const ChildScheduleState({
    required this.studentId,
    this.scheduleSection = const ScheduleSectionState<Schedule?>(),
    this.summarySection = const ScheduleSectionState<ProgressSummary>(),
    this.todaySection = const ScheduleSectionState<List<TodayTopicItem>>(),
    this.dueRevisionsSection = const ScheduleSectionState<List<DueRevisionItem>>(),
    this.isSubmittingProgress = false,
    this.actionError,
  });

  final String studentId;
  final ScheduleSectionState<Schedule?> scheduleSection;
  final ScheduleSectionState<ProgressSummary> summarySection;
  final ScheduleSectionState<List<TodayTopicItem>> todaySection;
  final ScheduleSectionState<List<DueRevisionItem>> dueRevisionsSection;
  final bool isSubmittingProgress;
  final String? actionError;

  Schedule? get scheduleDto => scheduleSection.data;

  StudySchedule? get domainSchedule =>
      scheduleDto != null ? StudySchedule.fromDto(scheduleDto!) : null;

  ChildScheduleState copyWith({
    String? studentId,
    ScheduleSectionState<Schedule?>? scheduleSection,
    ScheduleSectionState<ProgressSummary>? summarySection,
    ScheduleSectionState<List<TodayTopicItem>>? todaySection,
    ScheduleSectionState<List<DueRevisionItem>>? dueRevisionsSection,
    bool? isSubmittingProgress,
    String? Function()? actionError,
  }) {
    return ChildScheduleState(
      studentId: studentId ?? this.studentId,
      scheduleSection: scheduleSection ?? this.scheduleSection,
      summarySection: summarySection ?? this.summarySection,
      todaySection: todaySection ?? this.todaySection,
      dueRevisionsSection: dueRevisionsSection ?? this.dueRevisionsSection,
      isSubmittingProgress: isSubmittingProgress ?? this.isSubmittingProgress,
      actionError: actionError != null ? actionError() : this.actionError,
    );
  }
}

/// Controller for child schedule sections and optimistic progress updates with
/// automatic rollback when the backend rejects a mutation (Task 8.2).
class ChildScheduleController extends StateNotifier<ChildScheduleState> {
  ChildScheduleController({
    required ChildScheduleRepository repository,
    required String studentId,
  })  : _repo = repository,
        super(ChildScheduleState(studentId: studentId));

  final ChildScheduleRepository _repo;

  /// Loads active schedule, then summary, today enrichment, and due revisions
  /// with independent per-section state tracking.
  Future<void> loadSchedule({bool preserveExisting = false}) async {
    if (state.studentId.isEmpty) {
      state = state.copyWith(
        scheduleSection: state.scheduleSection.toError('Student session unavailable.'),
        actionError: () => null,
      );
      return;
    }

    state = state.copyWith(
      scheduleSection: state.scheduleSection.toLoading(preserveData: preserveExisting),
      actionError: () => null,
    );

    final activeResult = await _repo.getActiveSchedule(state.studentId);
    if (!mounted) return;

    switch (activeResult) {
      case ApiFailure(error: final err):
        state = state.copyWith(
          scheduleSection: state.scheduleSection.toError(
            err.message,
            preserveData: preserveExisting,
          ),
        );
        return;
      case ApiSuccess(data: final schedule):
        state = state.copyWith(
          scheduleSection: state.scheduleSection.toContent(schedule),
        );
        if (schedule != null) {
          await Future.wait(<Future<void>>[
            _loadSummary(schedule.scheduleId),
            _loadTodayEnrichment(schedule.scheduleId),
            _loadDueRevisions(),
          ]);
        } else {
          state = state.copyWith(
            summarySection: const ScheduleSectionState<ProgressSummary>()
                .toContent(const ProgressSummary()),
            todaySection: const ScheduleSectionState<List<TodayTopicItem>>()
                .toContent(const <TodayTopicItem>[]),
          );
          await _loadDueRevisions();
        }
    }
  }

  Future<void> _loadSummary(String scheduleId) async {
    state = state.copyWith(
      summarySection: state.summarySection.toLoading(preserveData: true),
    );
    final res = await _repo.getProgressSummary(scheduleId);
    if (!mounted) return;
    switch (res) {
      case ApiSuccess(data: final summary):
        state = state.copyWith(
          summarySection: state.summarySection.toContent(summary),
        );
      case ApiFailure(error: final err):
        state = state.copyWith(
          summarySection: state.summarySection.toError(err.message, preserveData: true),
        );
    }
  }

  Future<void> _loadTodayEnrichment(String scheduleId) async {
    state = state.copyWith(
      todaySection: state.todaySection.toLoading(preserveData: true),
    );
    final res = await _repo.getTodayEnrichment(scheduleId);
    if (!mounted) return;
    switch (res) {
      case ApiSuccess(data: final items):
        state = state.copyWith(
          todaySection: state.todaySection.toContent(items),
        );
      case ApiFailure(error: final err):
        state = state.copyWith(
          todaySection: state.todaySection.toError(err.message, preserveData: true),
        );
    }
  }

  Future<void> _loadDueRevisions() async {
    state = state.copyWith(
      dueRevisionsSection:
          state.dueRevisionsSection.toLoading(preserveData: true),
    );
    final res = await _repo.getDueRevisions(state.studentId);
    if (!mounted) return;
    switch (res) {
      case ApiSuccess(data: final items):
        state = state.copyWith(
          dueRevisionsSection: state.dueRevisionsSection.toContent(items),
        );
      case ApiFailure(error: final err):
        state = state.copyWith(
          dueRevisionsSection:
              state.dueRevisionsSection.toError(err.message, preserveData: true),
        );
    }
  }

  /// Optimistically updates the target day's completion status & percentage,
  /// persisting via API and rolling back cleanly to the prior snapshot on failure.
  Future<bool> updateDayProgressOptimistic(ProgressUpdate update) async {
    final previousSchedule = state.scheduleDto;
    if (previousSchedule == null) return false;

    final updatedDays = previousSchedule.days.map((day) {
      if (day.dayNumber != update.dayNumber) return day;
      return day.copyWith(
        completed: update.status == 'completed' || update.completionPercentage >= 100.0,
        completionPercentage: update.completionPercentage,
      );
    }).toList(growable: false);

    final optimisticSchedule = previousSchedule.copyWith(days: updatedDays);

    state = state.copyWith(
      scheduleSection: state.scheduleSection.toContent(optimisticSchedule),
      isSubmittingProgress: true,
      actionError: () => null,
    );

    final result = await _repo.updateProgress(update);
    if (!mounted) return false;

    switch (result) {
      case ApiSuccess():
        state = state.copyWith(isSubmittingProgress: false);
        await _loadSummary(previousSchedule.scheduleId);
        return true;
      case ApiFailure(error: final err):
        // Roll back to pre-mutation snapshot on failure.
        state = state.copyWith(
          scheduleSection: state.scheduleSection.toContent(previousSchedule),
          isSubmittingProgress: false,
          actionError: () => err.message,
        );
        return false;
    }
  }

  /// Optimistically removes a due-revision item when marked complete, rolling back on failure.
  Future<bool> markDueRevisionCompleteOptimistic(String topicId) async {
    final previousItems =
        state.dueRevisionsSection.data ?? const <DueRevisionItem>[];
    final nextItems = previousItems
        .where((item) => item.topicId != topicId)
        .toList(growable: false);

    state = state.copyWith(
      dueRevisionsSection: state.dueRevisionsSection.toContent(nextItems),
      actionError: () => null,
    );

    final result = await _repo.markRevisionComplete(
      studentId: state.studentId,
      topicId: topicId,
    );
    if (!mounted) return false;

    switch (result) {
      case ApiSuccess():
        return true;
      case ApiFailure(error: final err):
        state = state.copyWith(
          dueRevisionsSection: state.dueRevisionsSection.toContent(previousItems),
          actionError: () => err.message,
        );
        return false;
    }
  }
}
