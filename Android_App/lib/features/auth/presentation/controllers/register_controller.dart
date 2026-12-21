import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_result.dart';
import '../../domain/models/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';

enum RegisterStatus { idle, loading, success, failure }

@immutable
class RegisterState {
  const RegisterState({
    this.status = RegisterStatus.idle,
    this.user,
    this.error,
    this.fieldErrors = const <String, String>{},
  });

  final RegisterStatus status;
  final AuthUser? user;
  final ApiError? error;
  final Map<String, String> fieldErrors;

  bool get isLoading => status == RegisterStatus.loading;

  RegisterState copyWith({
    RegisterStatus? status,
    AuthUser? Function()? user,
    ApiError? Function()? error,
    Map<String, String>? fieldErrors,
  }) {
    return RegisterState(
      status: status ?? this.status,
      user: user != null ? user() : this.user,
      error: error != null ? error() : this.error,
      fieldErrors: fieldErrors ?? this.fieldErrors,
    );
  }
}

/// Manages parent registration state, field-level 422 mapping, and errors.
class RegisterController extends StateNotifier<RegisterState> {
  RegisterController({required AuthRepository repository})
      : _repository = repository,
        super(const RegisterState());

  final AuthRepository _repository;

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String repeatPassword,
    required String mobileNumber,
  }) async {
    state = state.copyWith(
      status: RegisterStatus.loading,
      error: () => null,
      fieldErrors: const <String, String>{},
    );

    final result = await _repository.registerParentSimple(
      name: name,
      email: email,
      password: password,
      repeatPassword: repeatPassword,
      mobileNumber: mobileNumber,
    );

    return switch (result) {
      ApiSuccess<AuthUser>(:final data) => () {
          state = state.copyWith(
            status: RegisterStatus.success,
            user: () => data,
            error: () => null,
            fieldErrors: const <String, String>{},
          );
          return true;
        }(),
      ApiFailure<AuthUser>(:final error) => () {
          state = state.copyWith(
            status: RegisterStatus.failure,
            error: () => error,
            fieldErrors: _extractFieldErrors(error),
          );
          return false;
        }(),
    };
  }

  void clearError() {
    state = state.copyWith(
      status: RegisterStatus.idle,
      error: () => null,
      fieldErrors: const <String, String>{},
    );
  }

  static Map<String, String> _extractFieldErrors(ApiError error) {
    final details = error.details;
    final mapped = <String, String>{};
    if (details is List) {
      for (final item in details) {
        if (item is Map) {
          final loc = item['loc'];
          final msg = item['msg']?.toString();
          if (loc is List && loc.isNotEmpty && msg != null && msg.isNotEmpty) {
            final field = loc.last.toString();
            mapped[field] = msg;
          }
        }
      }
    } else if (details is Map) {
      for (final entry in details.entries) {
        final value = entry.value?.toString();
        if (value != null && value.isNotEmpty) {
          mapped[entry.key.toString()] = value;
        }
      }
    }
    return mapped;
  }
}
