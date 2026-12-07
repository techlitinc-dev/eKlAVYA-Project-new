import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/custom_test_remote_data_source.dart';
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

/// Provider for the Phase 13 CTG controller.
final ctgControllerProvider =
    StateNotifierProvider.autoDispose<CtgController, CtgState>((ref) {
  final repository = ref.watch(customTestRepositoryProvider);
  return CtgController(repository: repository);
});
