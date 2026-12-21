import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/network/dio_provider.dart';
import '../../data/cache/pyq_page_cache.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/repositories/pyq_repository_impl.dart';
import '../../domain/repositories/pyq_repository.dart';
import '../controllers/practice_controller.dart';
import '../controllers/pyq_controller.dart';

/// Shared 60 s TTL cache for filtered PYQ question pages (`F042` / Task 10.2).
final pyqPageCacheProvider = Provider<PyqPageCache>((ref) {
  return PyqPageCache();
});

/// Provider for extended [PyqBankRemoteDataSource] (`Task 10.2–10.5`).
final pyqBankRemoteDataSourceProvider = Provider<PyqBankRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return PyqRemoteDataSourceImpl(dio: dio);
});

/// Provider for legacy [PyqRemoteDataSource].
final pyqRemoteDataSourceProvider = Provider<PyqRemoteDataSource>((ref) {
  return ref.watch(pyqBankRemoteDataSourceProvider);
});

/// Provider for extended [PyqBankRepository] (`Task 10.2–10.5`).
final pyqBankRepositoryProvider = Provider<PyqBankRepository>((ref) {
  final remote = ref.watch(pyqBankRemoteDataSourceProvider);
  return PyqRepositoryImpl(remoteDataSource: remote);
});

/// Provider for legacy [PyqRepository].
final pyqRepositoryProvider = Provider<PyqRepository>((ref) {
  return ref.watch(pyqBankRepositoryProvider);
});

/// Provider for the Phase 10 [PracticeController] (`Task 10.2–10.5`).
final practiceControllerProvider =
    StateNotifierProvider.autoDispose<PracticeController, PracticeState>((ref) {
  final repository = ref.watch(pyqBankRepositoryProvider);
  final cache = ref.watch(pyqPageCacheProvider);
  return PracticeController(repository: repository, cache: cache);
});

/// Provider for the legacy Phase 12 / Task 10.3 unified PYQ controller.
final pyqControllerProvider =
    StateNotifierProvider.autoDispose<PyqController, PyqState>((ref) {
  final repository = ref.watch(pyqRepositoryProvider);
  final cache = ref.watch(pyqPageCacheProvider);
  return PyqController(repository: repository, cache: cache);
});
