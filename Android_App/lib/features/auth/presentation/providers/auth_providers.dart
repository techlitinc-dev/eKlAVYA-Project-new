import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/dio_provider.dart';
import '../../../../core/session/session_providers.dart';
import '../../data/datasources/auth_remote_data_source.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/session_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/session_repository.dart';
import '../controllers/forgot_password_controller.dart';
import '../controllers/login_controller.dart';
import '../controllers/register_controller.dart';
import '../controllers/verification_controller.dart';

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

/// Provider for parent auth, verification, and password recovery repository.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final remote = ref.watch(authRemoteDataSourceProvider);
  final sessionManager = ref.watch(sessionManagerProvider);
  return AuthRepositoryImpl(
    remoteDataSource: remote,
    sessionManager: sessionManager,
  );
});

/// Provider for parent registration state controller.
final registerControllerProvider =
    StateNotifierProvider.autoDispose<RegisterController, RegisterState>((ref) {
  return RegisterController(repository: ref.watch(authRepositoryProvider));
});

/// Parameters for instantiating [verificationControllerProvider].
typedef VerificationTargetArgs = ({
  VerificationChannel channel,
  String target,
});

/// Family provider for email & phone verification controllers.
final verificationControllerProvider = StateNotifierProvider.autoDispose
    .family<VerificationController, VerificationState, VerificationTargetArgs>(
        (ref, args) {
  return VerificationController(
    repository: ref.watch(authRepositoryProvider),
    channel: args.channel,
    target: args.target,
  );
});

/// Provider for parent email login controller.
final loginControllerProvider =
    StateNotifierProvider.autoDispose<LoginController, LoginState>((ref) {
  return LoginController(repository: ref.watch(authRepositoryProvider));
});

/// Provider for parent forgot-password flow controller.
final forgotPasswordControllerProvider = StateNotifierProvider.autoDispose<
    ForgotPasswordController, ForgotPasswordState>((ref) {
  return ForgotPasswordController(
    repository: ref.watch(authRepositoryProvider),
  );
});

/// Provider for student forgot-password flow controller.
final childForgotPasswordControllerProvider = StateNotifierProvider.autoDispose<
    ForgotPasswordController, ForgotPasswordState>((ref) {
  return ForgotPasswordController(
    repository: ref.watch(authRepositoryProvider),
    isStudent: true,
  );
});

