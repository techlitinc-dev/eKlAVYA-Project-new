import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/revision_remote_data_source.dart';
import '../../data/repositories/revision_repository_impl.dart';
import '../../domain/repositories/revision_repository.dart';
import '../controllers/revision_controller.dart';

/// Provider for [RevisionRemoteDataSource].
final revisionRemoteDataSourceProvider =
    Provider<RevisionRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return RevisionRemoteDataSourceImpl(dio: dio);
});

/// Provider for [RevisionRepository].
final revisionRepositoryProvider = Provider<RevisionRepository>((ref) {
  final remote = ref.watch(revisionRemoteDataSourceProvider);
  return RevisionRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 15 revision controller.
final revisionControllerProvider =
    StateNotifierProvider.autoDispose<RevisionController, RevisionState>((ref) {
  final repository = ref.watch(revisionRepositoryProvider);
  return RevisionController(repository: repository);
});
