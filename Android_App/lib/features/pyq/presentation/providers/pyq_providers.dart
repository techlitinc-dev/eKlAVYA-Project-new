import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/repositories/pyq_repository_impl.dart';
import '../../domain/repositories/pyq_repository.dart';
import '../controllers/pyq_controller.dart';

/// Provider for [PyqRemoteDataSource].
final pyqRemoteDataSourceProvider = Provider<PyqRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return PyqRemoteDataSourceImpl(dio: dio);
});

/// Provider for [PyqRepository].
final pyqRepositoryProvider = Provider<PyqRepository>((ref) {
  final remote = ref.watch(pyqRemoteDataSourceProvider);
  return PyqRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 12 PYQ controller.
final pyqControllerProvider =
    StateNotifierProvider.autoDispose<PyqController, PyqState>((ref) {
  final repository = ref.watch(pyqRepositoryProvider);
  return PyqController(repository: repository);
});
