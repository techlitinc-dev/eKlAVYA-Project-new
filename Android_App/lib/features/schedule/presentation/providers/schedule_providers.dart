import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../../parent/presentation/providers/parent_providers.dart';
import '../../data/datasources/schedule_local_data_source.dart';
import '../../data/datasources/schedule_remote_data_source.dart';
import '../../data/dto/schedule_dtos.dart';
import '../../data/repositories/schedule_repository_impl.dart';
import '../../domain/models/schedule_models.dart';
import '../../domain/repositories/schedule_repository.dart';
import '../controllers/child_schedule_controller.dart';

/// Provider for [ScheduleRemoteDataSource].
final scheduleRemoteDataSourceProvider = Provider<ScheduleRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ScheduleRemoteDataSourceImpl(dio: dio);
});

/// Provider for [ScheduleLocalDataSource].
final scheduleLocalDataSourceProvider = Provider<ScheduleLocalDataSource>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return ScheduleLocalDataSourceImpl(preferences: prefs);
});

/// Provider for [ScheduleRepository].
final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  final remote = ref.watch(scheduleRemoteDataSourceProvider);
  final local = ref.watch(scheduleLocalDataSourceProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return ScheduleRepositoryImpl(
    remoteDataSource: remote,
    localDataSource: local,
    sessionManager: sessionManager,
  );
});

/// Provider for [ParentScheduleRepository].
final parentScheduleRepositoryProvider = Provider<ParentScheduleRepository>((ref) {
  return ref.watch(scheduleRepositoryProvider) as ParentScheduleRepository;
});

/// Provider for [ChildScheduleRepository].
final childScheduleRepositoryProvider = Provider<ChildScheduleRepository>((ref) {
  return ref.watch(scheduleRepositoryProvider) as ChildScheduleRepository;
});

/// Asynchronous provider for student's active schedule.
final activeScheduleProvider =
    FutureProvider.autoDispose.family<Schedule?, String>((ref, studentId) async {
  if (studentId.isEmpty) return null;
  final repo = ref.watch(scheduleRepositoryProvider);
  final result = await repo.getActiveSchedule(studentId);
  return switch (result) {
    ApiSuccess(data: final schedule) => schedule,
    ApiFailure(error: final err) => throw Exception(err.message),
  };
}, retry: (_, _) => null);

/// Asynchronous provider for schedule progress summary.
final progressSummaryProvider =
    FutureProvider.autoDispose.family<ProgressSummary, String>((ref, scheduleId) async {
  if (scheduleId.isEmpty) return const ProgressSummary();
  final repo = ref.watch(scheduleRepositoryProvider);
  final result = await repo.getProgressSummary(scheduleId);
  return switch (result) {
    ApiSuccess(data: final summary) => summary,
    ApiFailure(error: final err) => throw Exception(err.message),
  };
}, retry: (_, _) => null);

/// Asynchronous provider for student's schedule history.
final scheduleHistoryProvider =
    FutureProvider.autoDispose.family<List<Schedule>, String>((ref, studentId) async {
  if (studentId.isEmpty) return const [];
  final repo = ref.watch(scheduleRepositoryProvider);
  final result = await repo.getStudentHistory(studentId);
  return switch (result) {
    ApiSuccess(data: final history) => history,
    ApiFailure(error: final err) => throw Exception(err.message),
  };
}, retry: (_, _) => null);

/// Non-blocking provider for today's topic enrichment (Phase 11 text.md §2.10).
/// If the endpoint returns 500 or 404, returns empty list without failing or crashing.
final todayEnrichmentProvider =
    FutureProvider.autoDispose.family<List<TodayTopicItem>, String>((ref, scheduleId) async {
  if (scheduleId.isEmpty) return const [];
  final repo = ref.watch(scheduleRepositoryProvider);
  final result = await repo.getTodayEnrichment(scheduleId);
  return switch (result) {
    ApiSuccess(data: final items) => items,
    ApiFailure() => const <TodayTopicItem>[], // Non-blocking: 500 leaves main schedule intact
  };
});

/// Section-isolated Child Schedule controller supporting optimistic rollback.
final childScheduleControllerProvider = StateNotifierProvider.autoDispose
    .family<ChildScheduleController, ChildScheduleState, String>(
  (ref, studentId) {
    final repo = ref.watch(childScheduleRepositoryProvider);
    final controller = ChildScheduleController(
      repository: repo,
      studentId: studentId,
    );
    if (studentId.isNotEmpty) {
      controller.loadSchedule();
    }
    return controller;
  },
);

/// Due spaced-repetition revisions for [studentId].
final dueRevisionsProvider =
    FutureProvider.autoDispose.family<List<DueRevisionItem>, String>(
  (ref, studentId) async {
    if (studentId.isEmpty) return const [];
    final repo = ref.watch(scheduleRepositoryProvider);
    final result = await repo.getDueRevisions(studentId);
    return switch (result) {
      ApiSuccess(data: final items) => items,
      ApiFailure() => const <DueRevisionItem>[],
    };
  },
  retry: (_, _) => null,
);

/// Query key for resolving study materials for a scheduled topic.
typedef StudyMaterialQuery = ({
  String examType,
  String subject,
  String topic,
  String studentId,
});

/// Resolves curated study materials and practice sets for a topic (`GET /api/study-materials/resolve`).
final topicMaterialBundleProvider = FutureProvider.autoDispose
    .family<TopicMaterialBundle, StudyMaterialQuery>(
  (ref, query) async {
    final repo = ref.watch(scheduleRepositoryProvider);
    final result = await repo.resolveStudyMaterials(
      examType: query.examType,
      subject: query.subject,
      topic: query.topic,
      studentId: query.studentId,
    );
    return switch (result) {
      ApiSuccess(data: final bundle) => bundle,
      ApiFailure(error: final err) => throw err,
    };
  },
  retry: (_, _) => null,
);

/// Linked children list for parent schedule pages (`>1` triggers multi-child selector).
/// Fails gracefully to empty list when called in standalone child/mock contexts.
final parentLinkedChildrenProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  try {
    final session = ref.read(sessionManagerProvider).currentSession;
    final parentId = (session != null && !session.isStudent) ? session.actorId : '';
    if (parentId.isEmpty) return const <Map<String, dynamic>>[];
    final res = await ref.read(parentRepositoryProvider).getChildren(parentId);
    return switch (res) {
      ApiSuccess(data: final list) => list,
      ApiFailure() => const <Map<String, dynamic>>[],
    };
  } catch (_) {
    return const <Map<String, dynamic>>[];
  }
}, retry: (_, _) => null);
