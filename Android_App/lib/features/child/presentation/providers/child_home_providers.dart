import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/child_home_remote_data_source.dart';
import '../../data/repositories/child_home_repository_impl.dart';
import '../../domain/repositories/child_home_repository.dart';

/// Provider for [ChildHomeRemoteDataSource].
final childHomeRemoteDataSourceProvider =
    Provider<ChildHomeRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ChildHomeRemoteDataSourceImpl(dio: dio);
});

/// Provider for [ChildHomeRepository].
final childHomeRepositoryProvider = Provider<ChildHomeRepository>((ref) {
  final remote = ref.watch(childHomeRemoteDataSourceProvider);
  return ChildHomeRepositoryImpl(remoteDataSource: remote);
});
