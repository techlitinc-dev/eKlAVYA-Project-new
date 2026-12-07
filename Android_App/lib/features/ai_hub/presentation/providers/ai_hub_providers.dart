import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/ai_hub_remote_data_source.dart';
import '../../data/datasources/image_picker_gateway.dart';
import '../../data/repositories/ai_hub_repository_impl.dart';
import '../../domain/repositories/ai_hub_repository.dart';
import '../controllers/ai_hub_controller.dart';

/// Provider for [ImagePickerGateway].
final imagePickerGatewayProvider = Provider<ImagePickerGateway>((ref) {
  return ImagePickerGatewayImpl();
});

/// Provider for [AiHubRemoteDataSource].
final aiHubRemoteDataSourceProvider = Provider<AiHubRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return AiHubRemoteDataSourceImpl(dio: dio);
});

/// Provider for [AiHubRepository].
final aiHubRepositoryProvider = Provider<AiHubRepository>((ref) {
  final remote = ref.watch(aiHubRemoteDataSourceProvider);
  return AiHubRepositoryImpl(remoteDataSource: remote);
});

/// Provider for the Phase 14 AI Hub controller.
final aiHubControllerProvider =
    StateNotifierProvider.autoDispose<AiHubController, AiHubState>((ref) {
  final repository = ref.watch(aiHubRepositoryProvider);
  final imagePicker = ref.watch(imagePickerGatewayProvider);
  return AiHubController(repository: repository, imagePicker: imagePicker);
});
