import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/onboarding_remote_data_source.dart';
import '../../data/datasources/parent_monitoring_remote_data_source.dart';
import '../../data/datasources/parent_remote_data_source.dart';
import '../../data/repositories/onboarding_repository_impl.dart';
import '../../data/repositories/parent_repository_impl.dart';
import '../../domain/repositories/onboarding_repository.dart';
import '../../domain/repositories/parent_repository.dart';

/// Provider for parent remote data source.
final parentRemoteDataSourceProvider = Provider<ParentRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ParentRemoteDataSourceImpl(dio: dio);
});

/// Provider for the Phase 17 parent monitoring data source (hermes overview
/// + bilingual daily summaries).
final parentMonitoringRemoteDataSourceProvider =
    Provider<ParentMonitoringRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ParentMonitoringRemoteDataSourceImpl(dio: dio);
});

/// Provider for parent repository.
final parentRepositoryProvider = Provider<ParentRepository>((ref) {
  final remote = ref.watch(parentRemoteDataSourceProvider);
  return ParentRepositoryImpl(remoteDataSource: remote);
});

/// Provider for onboarding remote data source.
final onboardingRemoteDataSourceProvider = Provider<OnboardingRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return OnboardingRemoteDataSourceImpl(dio: dio);
});

/// Provider for onboarding repository.
final onboardingRepositoryProvider = Provider<OnboardingRepository>((ref) {
  final remote = ref.watch(onboardingRemoteDataSourceProvider);
  return OnboardingRepositoryImpl(remoteDataSource: remote);
});

