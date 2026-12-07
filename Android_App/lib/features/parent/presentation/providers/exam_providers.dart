import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/exam_remote_data_source.dart';
import '../../data/repositories/exam_repository_impl.dart';
import '../../domain/repositories/exam_repository.dart';

/// Provider for [ExamRemoteDataSource].
final examRemoteDataSourceProvider = Provider<ExamRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ExamRemoteDataSourceImpl(dio: dio);
});

/// Provider for [ExamRepository].
final examRepositoryProvider = Provider<ExamRepository>((ref) {
  final remote = ref.watch(examRemoteDataSourceProvider);
  return ExamRepositoryImpl(remoteDataSource: remote);
});
