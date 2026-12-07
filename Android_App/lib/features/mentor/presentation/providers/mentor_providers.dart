import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/mentor_remote_data_source.dart';
import '../../data/repositories/mentor_repository_impl.dart';
import '../../domain/repositories/mentor_repository.dart';
import '../controllers/mentor_controller.dart';

/// Provider for [MentorRemoteDataSource].
final mentorRemoteDataSourceProvider = Provider<MentorRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return MentorRemoteDataSourceImpl(dio: dio);
});

/// Provider for [MentorRepository].
final mentorRepositoryProvider = Provider<MentorRepository>((ref) {
  final remote = ref.watch(mentorRemoteDataSourceProvider);
  return MentorRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 11 mentor controller.
final mentorControllerProvider =
    StateNotifierProvider.autoDispose<MentorController, MentorState>((ref) {
  final repository = ref.watch(mentorRepositoryProvider);
  final remote = ref.watch(mentorRemoteDataSourceProvider);
  return MentorController(
    repository: repository,
    remoteDataSource: remote,
  );
});
