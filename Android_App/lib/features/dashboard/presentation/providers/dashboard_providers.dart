import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/child_dashboard_remote_data_source.dart';
import '../../data/repositories/child_dashboard_repository_impl.dart';
import '../../domain/repositories/child_dashboard_repository.dart';
import '../controllers/child_dashboard_controller.dart';

/// Provider for Phase 06 [ChildDashboardRemoteDataSource].
final childDashboardRemoteDataSourceProvider =
    Provider<ChildDashboardRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ChildDashboardRemoteDataSourceImpl(dio: dio);
});

/// Provider for Phase 06 [ChildDashboardRepository].
final childDashboardRepositoryProvider =
    Provider<ChildDashboardRepository>((ref) {
  final remote = ref.watch(childDashboardRemoteDataSourceProvider);
  return ChildDashboardRepositoryImpl(remoteDataSource: remote);
});

/// StateNotifier provider driving the Phase 06 Student Dashboard.
final dashboardControllerProvider = StateNotifierProvider.autoDispose<
    ChildDashboardController, ChildDashboardState>((ref) {
  final repo = ref.watch(childDashboardRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return ChildDashboardController(
    repository: repo,
    sessionReader: sessionManager.getSession,
    activeSessionReader: () => sessionManager.currentSession,
  );
});
