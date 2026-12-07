import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/child_profile_remote_data_source.dart';
import '../../data/repositories/child_profile_repository_impl.dart';
import '../../domain/repositories/child_profile_repository.dart';

/// Provider for [ChildProfileRemoteDataSource].
final childProfileRemoteDataSourceProvider =
    Provider<ChildProfileRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ChildProfileRemoteDataSourceImpl(dio: dio);
});

/// Provider for [ChildProfileRepository].
final childProfileRepositoryProvider =
    Provider<ChildProfileRepository>((ref) {
  final remote = ref.watch(childProfileRemoteDataSourceProvider);
  return ChildProfileRepositoryImpl(remoteDataSource: remote);
});
