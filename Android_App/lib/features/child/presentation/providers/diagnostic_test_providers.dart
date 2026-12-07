import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/diagnostic_test_remote_data_source.dart';
import '../../data/datasources/test_local_data_source.dart';
import '../../data/repositories/diagnostic_test_repository_impl.dart';
import '../../domain/repositories/diagnostic_test_repository.dart';
import '../controllers/test_session_controller.dart';

/// Provider for [DiagnosticTestRemoteDataSource].
final diagnosticTestRemoteDataSourceProvider =
    Provider<DiagnosticTestRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return DiagnosticTestRemoteDataSourceImpl(dio: dio);
});

/// Provider for [TestLocalDataSource].
final testLocalDataSourceProvider = Provider<TestLocalDataSource>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return TestLocalDataSourceImpl(preferences: prefs);
});

/// Provider for [DiagnosticTestRepository].
final diagnosticTestRepositoryProvider =
    Provider<DiagnosticTestRepository>((ref) {
  final remote = ref.watch(diagnosticTestRemoteDataSourceProvider);
  return DiagnosticTestRepositoryImpl(remoteDataSource: remote);
});

/// Provider family for [TestSessionController] keyed by testId.
final testSessionControllerProvider = StateNotifierProvider.autoDispose
    .family<TestSessionController, TestSessionState, String>((ref, testId) {
  final repo = ref.watch(diagnosticTestRepositoryProvider);
  final local = ref.watch(testLocalDataSourceProvider);
  final session = ref.watch(sessionManagerProvider);
  final controller = TestSessionController(
    repository: repo,
    localDataSource: local,
    sessionManager: session,
  );
  controller.init(testId);
  return controller;
});

