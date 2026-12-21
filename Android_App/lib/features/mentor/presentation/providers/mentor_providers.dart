import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/hermes_remote_data_source.dart';
import '../../data/datasources/mentor_remote_data_source.dart';
import '../../data/repositories/mentor_repository_impl.dart';
import '../../domain/repositories/mentor_repository.dart';
import '../controllers/mentor_chat_controller.dart';
import '../controllers/mentor_controller.dart';

/// Provider for full Hermes [HermesRemoteDataSource] (Task 9.2).
final hermesRemoteDataSourceProvider = Provider<HermesRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return HermesRemoteDataSourceImpl(dio: dio);
});

/// Provider for legacy [MentorRemoteDataSource] contract.
final mentorRemoteDataSourceProvider = Provider<MentorRemoteDataSource>((ref) {
  return ref.watch(hermesRemoteDataSourceProvider);
});

/// Provider for full [HermesRepository] contract (Task 9.2).
final hermesRepositoryProvider = Provider<HermesRepository>((ref) {
  final remote = ref.watch(hermesRemoteDataSourceProvider);
  return MentorRepositoryImpl(remoteDataSource: remote);
});

/// Provider for legacy [MentorRepository] contract.
final mentorRepositoryProvider = Provider<MentorRepository>((ref) {
  return ref.watch(hermesRepositoryProvider);
});

/// Provider for the Phase 09 Task 9.2 [MentorChatController].
final mentorChatControllerProvider =
    StateNotifierProvider.autoDispose<MentorChatController, MentorChatState>(
        (ref) {
  final repository = ref.watch(hermesRepositoryProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  return MentorChatController(
    repository: repository,
    prefs: prefs,
  );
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
