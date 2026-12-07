import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/auth_remote_data_source.dart';
import '../../data/repositories/session_repository_impl.dart';
import '../../domain/repositories/session_repository.dart';

/// Provider for the real authentication remote data source.
final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  final refreshDio = ref.watch(refreshDioProvider);
  return AuthRemoteDataSourceImpl(dio: dio, refreshDio: refreshDio);
});

/// Provider for the real session repository.
final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  final remote = ref.watch(authRemoteDataSourceProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return SessionRepositoryImpl(
    remoteDataSource: remote,
    sessionManager: sessionManager,
  );
});

