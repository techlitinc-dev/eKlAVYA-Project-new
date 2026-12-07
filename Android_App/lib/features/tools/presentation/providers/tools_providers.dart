import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../ai_hub/presentation/providers/ai_hub_providers.dart';
import '../../data/datasources/tools_remote_data_source.dart';
import '../../data/repositories/tools_repository_impl.dart';
import '../../domain/repositories/tools_repository.dart';
import '../controllers/tools_controller.dart';

/// Provider for [ToolsRemoteDataSource].
final toolsRemoteDataSourceProvider = Provider<ToolsRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return ToolsRemoteDataSourceImpl(dio: dio);
});

/// Provider for [ToolsRepository].
final toolsRepositoryProvider = Provider<ToolsRepository>((ref) {
  final remote = ref.watch(toolsRemoteDataSourceProvider);
  return ToolsRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 16 tools controller.
final toolsControllerProvider =
    StateNotifierProvider.autoDispose<ToolsController, ToolsState>((ref) {
  final repository = ref.watch(toolsRepositoryProvider);
  final imagePicker = ref.watch(imagePickerGatewayProvider);
  return ToolsController(repository: repository, imagePicker: imagePicker);
});
