import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../data/datasources/ai_hub_remote_data_source.dart';
import '../../data/datasources/image_picker_gateway.dart';
import '../../data/repositories/ai_hub_repository_impl.dart';
import '../../domain/repositories/ai_hub_repository.dart';
import '../controllers/ai_hub_controller.dart';
import '../controllers/doubt_solver_controller.dart';

/// Provider for [AppSettingsLauncher] (`Task 9.5` camera permission denied).
final appSettingsLauncherProvider = Provider<AppSettingsLauncher>((ref) {
  return MethodChannelAppSettingsLauncher();
});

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

/// Provider for the stage-aware SSE [DoubtSolverController] (`Task 9.4`).
final doubtSolverControllerProvider =
    StateNotifierProvider.autoDispose<DoubtSolverController, DoubtSolverState>(
        (ref) {
  final remote = ref.watch(aiHubRemoteDataSourceProvider);
  return DoubtSolverController(remoteDataSource: remote);
});

/// Provider for the Phase 14 AI Hub controller.
final aiHubControllerProvider =
    StateNotifierProvider.autoDispose<AiHubController, AiHubState>((ref) {
  final repository = ref.watch(aiHubRepositoryProvider);
  final imagePicker = ref.watch(imagePickerGatewayProvider);
  final settingsLauncher = ref.watch(appSettingsLauncherProvider);
  return AiHubController(
    repository: repository,
    imagePicker: imagePicker,
    settingsLauncher: settingsLauncher,
  );
});
