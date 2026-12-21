import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../domain/repositories/auth_repository.dart';

enum LoginStatus { idle, loading, success, failure }

@immutable
class LoginState {
  const LoginState({
    this.status = LoginStatus.idle,
    this.session,
    this.error,
  });

  final LoginStatus status;
  final Session? session;
  final ApiError? error;

  bool get isLoading => status == LoginStatus.loading;
  bool get isMaintenanceMode => error?.isMaintenanceMode ?? false;
  int? get retryAfterSeconds => error?.retryAfterSeconds;

  LoginState copyWith({
    LoginStatus? status,
    Session? Function()? session,
    ApiError? Function()? error,
  }) {
    return LoginState(
      status: status ?? this.status,
      session: session != null ? session() : this.session,
      error: error != null ? error() : this.error,
    );
  }
}

/// Manages parent email login and persists session via [AuthRepository].
class LoginController extends StateNotifier<LoginState> {
  LoginController({required AuthRepository repository})
      : _repository = repository,
        super(const LoginState());

  final AuthRepository _repository;

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(
      status: LoginStatus.loading,
      error: () => null,
    );

    final result = await _repository.loginParent(
      email: email,
      password: password,
    );

    return switch (result) {
      ApiSuccess<Session>(:final data) => () {
          state = state.copyWith(
            status: LoginStatus.success,
            session: () => data,
            error: () => null,
          );
          return true;
        }(),
      ApiFailure<Session>(:final error) => () {
          state = state.copyWith(
            status: LoginStatus.failure,
            error: () => error,
          );
          return false;
        }(),
    };
  }

  void clearError() {
    state = state.copyWith(status: LoginStatus.idle, error: () => null);
  }
}
