import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/schedule_local_data_source.dart';
import '../../data/datasources/schedule_remote_data_source.dart';
import '../../data/dto/schedule_dtos.dart';
import '../../data/repositories/schedule_repository_impl.dart';
import '../../domain/repositories/schedule_repository.dart';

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
});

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
});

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
});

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
