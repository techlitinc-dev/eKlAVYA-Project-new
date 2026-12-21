import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../../test_engine/domain/cbt_submission_gateway.dart';
import '../../../test_engine/presentation/controllers/test_session_controller.dart';
import '../../../test_engine/presentation/providers/test_engine_providers.dart';
import '../../data/datasources/custom_test_remote_data_source.dart';
import '../../data/repositories/custom_cbt_submission_gateway.dart';
import '../../data/repositories/custom_test_repository_impl.dart';
import '../../domain/repositories/custom_test_repository.dart';
import '../controllers/ctg_controller.dart';

/// Provider for [CustomTestRemoteDataSource].
final customTestRemoteDataSourceProvider =
    Provider<CustomTestRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return CustomTestRemoteDataSourceImpl(dio: dio);
});

/// Provider for [CustomTestRepository].
final customTestRepositoryProvider = Provider<CustomTestRepository>((ref) {
  final remote = ref.watch(customTestRemoteDataSourceProvider);
  return CustomTestRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Custom Test [CbtSubmissionGateway] (`POST /api/custom-test/submit`).
final customCbtGatewayProvider = Provider<CbtSubmissionGateway>((ref) {
  final repo = ref.watch(customTestRepositoryProvider);
  return CustomCbtSubmissionGateway(repository: repo);
});

/// Shared Phase-06 [TestSessionController] configured for Custom CBT tests (`Task 11.3`).
final customCbtSessionControllerProvider =
    StateNotifierProvider<TestSessionController, TestSessionState>((ref) {
  final store = ref.watch(cbtLocalStoreProvider);
  final gateway = ref.watch(customCbtGatewayProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return TestSessionController(
    localStore: store,
    gateway: gateway,
    studentIdReader: () =>
        sessionManager.currentSession?.childId ??
        sessionManager.currentSession?.actorId,
  );
});

/// Provider for the CTG wizard & homework controller.
final ctgControllerProvider =
    StateNotifierProvider.autoDispose<CtgController, CtgState>((ref) {
  final repository = ref.watch(customTestRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return CtgController(
    repository: repository,
    ownerId: sessionManager.currentSession?.actorId,
  );
});
