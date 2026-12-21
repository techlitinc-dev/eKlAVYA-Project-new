import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/api_result.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/analytics_local_data_source.dart';
import '../../data/datasources/analytics_remote_data_source.dart';
import '../../data/dto/analytics_dtos.dart';
import '../../data/repositories/analytics_repository_impl.dart';
import '../../domain/repositories/analytics_repository.dart';
import '../controllers/ai_processing_controller.dart';

/// Provider for [AnalyticsRemoteDataSource].
final analyticsRemoteDataSourceProvider =
    Provider<AnalyticsRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return AnalyticsRemoteDataSourceImpl(dio: dio);
});

/// Provider for [AnalyticsLocalDataSource].
final analyticsLocalDataSourceProvider =
    Provider<AnalyticsLocalDataSource>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return AnalyticsLocalDataSourceImpl(preferences: prefs);
});

/// Provider for [ChildAnalyticsRepository] (includes child trigger method).
final childAnalyticsRepositoryProvider =
    Provider<ChildAnalyticsRepository>((ref) {
  final remote = ref.watch(analyticsRemoteDataSourceProvider);
  final local = ref.watch(analyticsLocalDataSourceProvider);
  return AnalyticsRepositoryImpl(
    remoteDataSource: remote,
    localDataSource: local,
  );
});

/// Provider for read-only [AnalyticsRepository] (consumed by parent & results viewers).
/// Never exposes `triggerAnalysis`.
final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return ref.watch(childAnalyticsRepositoryProvider);
});

/// Controller family for [AiProcessingController] keyed by testId.
final aiProcessingControllerProvider = StateNotifierProvider.autoDispose
    .family<AiProcessingController, AiProcessingState, String>((ref, testId) {
  final childRepo = ref.watch(childAnalyticsRepositoryProvider);
  final local = ref.watch(analyticsLocalDataSourceProvider);
  final session = ref.watch(sessionManagerProvider);
  final studentId = session.currentSession?.actorId ?? '';

  final controller = AiProcessingController(
    childRepository: childRepo,
    localDataSource: local,
  );

  if (testId.isNotEmpty && studentId.isNotEmpty) {
    controller.startProcessing(testId: testId, studentId: studentId);
  }

  return controller;
});

/// FutureProvider family to fetch an [AnalyticsReport] by analyticsId.
final analyticsReportProvider = FutureProvider.autoDispose
    .family<AnalyticsReport, String>(
  (ref, analyticsId) async {
    final repo = ref.watch(analyticsRepositoryProvider);
    final result = await repo.getReport(analyticsId);
    return switch (result) {
      ApiSuccess(:final data) => data,
      ApiFailure(:final error) => throw error,
    };
  },
  retry: (_, _) => null,
);

/// FutureProvider family to fetch history of reports for a student.
final studentAnalyticsHistoryProvider = FutureProvider.autoDispose
    .family<List<AnalyticsReport>, String>(
  (ref, studentId) async {
    final repo = ref.watch(analyticsRepositoryProvider);
    final result = await repo.getStudentHistory(studentId);
    return switch (result) {
      ApiSuccess(:final data) => data,
      ApiFailure(:final error) => throw error,
    };
  },
  retry: (_, _) => null,
);

/// FutureProvider family to fetch optional AI insights for an analyticsId.
final reportInsightsProvider = FutureProvider.autoDispose
    .family<AnalyticsInsights?, String>((ref, analyticsId) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final result = await repo.getInsights(analyticsId);
  return switch (result) {
    ApiSuccess(:final data) => data,
    ApiFailure(:final error) => throw Exception(error.message),
  };
});

/// FutureProvider family to fetch HIGH-priority weak topics for an analyticsId.
final reportWeakTopicsProvider = FutureProvider.autoDispose
    .family<List<PriorityTopic>, String>((ref, analyticsId) async {
  final repo = ref.watch(analyticsRepositoryProvider);
  final result = await repo.getWeakTopics(analyticsId);
  return switch (result) {
    ApiSuccess(:final data) => data,
    ApiFailure(:final error) => throw Exception(error.message),
  };
});
