import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/child_remote_data_source.dart';
import '../../data/repositories/child_repository_impl.dart';
import '../../domain/repositories/child_repository.dart';
import '../controllers/child_profiles_controller.dart';
import '../controllers/link_child_controller.dart';

/// Provider for parent-side [ChildRemoteDataSource].
final childRemoteDataSourceProvider = Provider<ChildRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ChildRemoteDataSourceImpl(dio: dio);
});

/// Provider for parent-side [ChildRepository].
final childRepositoryProvider = Provider<ChildRepository>((ref) {
  final remote = ref.watch(childRemoteDataSourceProvider);
  return ChildRepositoryImpl(remoteDataSource: remote);
});

/// StateNotifier provider managing the parent's linked children list & CRUD.
final childProfilesControllerProvider = StateNotifierProvider.autoDispose<
    ChildProfilesController, ChildProfilesState>((ref) {
  final repo = ref.watch(childRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return ChildProfilesController(
    repository: repo,
    parentIdReader: () => sessionManager.currentSession?.actorId,
  );
});

/// StateNotifier provider for linking an existing student via OTP (Task 5.4).
final linkChildControllerProvider =
    StateNotifierProvider.autoDispose<LinkChildController, LinkChildState>(
        (ref) {
  final repo = ref.watch(childRepositoryProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return LinkChildController(
    repository: repo,
    parentIdReader: () => sessionManager.currentSession?.actorId,
  );
});
