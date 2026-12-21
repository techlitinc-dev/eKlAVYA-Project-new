import 'package:dio/dio.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/session/session.dart';
import '../../../../core/session/session_events.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/session/session_scope.dart';
import '../../domain/repositories/session_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../dto/auth_dtos.dart';

/// Concrete implementation of [SessionRepository] integrating real remote datasource
/// with local secure session storage and lifecycle events.
class SessionRepositoryImpl implements SessionRepository {
  SessionRepositoryImpl({
    required AuthRemoteDataSource remoteDataSource,
    required SessionManager sessionManager,
  })  : _remote = remoteDataSource,
        _manager = sessionManager;

  final AuthRemoteDataSource _remote;
  final SessionManager _manager;

  ApiResult<Session> _validateAndCreateSession({
    required LoginResponse response,
    required Role role,
  }) {
    if (response.token.isEmpty || response.refreshToken.isEmpty) {
      return const ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: 'Server returned empty access or refresh token.',
          httpStatus: 422,
          type: ApiErrorType.decode,
        ),
      );
    }

    if (role == Role.parent) {
      if (response.parentId == null || response.parentId!.isEmpty) {
        return const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Parent login response missing required parent_id.',
            httpStatus: 422,
            type: ApiErrorType.decode,
          ),
        );
      }
      if (response.isStudent == true) {
        return const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Parent login response incorrectly flagged as student.',
            httpStatus: 422,
            type: ApiErrorType.decode,
          ),
        );
      }
    } else {
      final childId = response.childId ?? response.studentId;
      if (childId == null || childId.isEmpty) {
        return const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Child login response missing required child_id.',
            httpStatus: 422,
            type: ApiErrorType.decode,
          ),
        );
      }
      if (response.isStudent != true) {
        return const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Child login response missing is_student: true flag.',
            httpStatus: 422,
            type: ApiErrorType.decode,
          ),
        );
      }
    }

    final session = Session(
      token: response.token,
      refreshToken: response.refreshToken,
      actorId: response.effectiveActorId!,
      displayName: response.effectiveDisplayName,
      email: response.email,
      linkedParentId: role == Role.child ? response.parentId : null,
      isStudent: role == Role.child,
      obtainedAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      expiresInSeconds: response.expiresIn ?? 86400,
    );

    return ApiSuccess(session);
  }

  @override
  Future<ApiResult<Session>> loginWithEmail(String email, String password) async {
    try {
      final response = await _remote.loginWithEmail(
        EmailLoginRequest(email: email, password: password),
      );
      final validationResult = _validateAndCreateSession(
        response: response,
        role: Role.parent,
      );
      if (validationResult is ApiSuccess<Session>) {
        await _manager.saveParentSession(validationResult.data);
      }
      return validationResult;
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Session>> loginWithPhone(String phone, String otp) async {
    try {
      final response = await _remote.loginWithPhone(
        PhoneLoginRequest(phone: phone, otp: otp),
      );
      final validationResult = _validateAndCreateSession(
        response: response,
        role: Role.parent,
      );
      if (validationResult is ApiSuccess<Session>) {
        await _manager.saveParentSession(validationResult.data);
      }
      return validationResult;
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Session>> loginWithGoogle(String idToken) async {
    try {
      final response = await _remote.loginWithGoogle(
        GoogleLoginRequest(idToken: idToken),
      );
      final validationResult = _validateAndCreateSession(
        response: response,
        role: Role.parent,
      );
      if (validationResult is ApiSuccess<Session>) {
        await _manager.saveParentSession(validationResult.data);
      }
      return validationResult;
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<Session>> loginChild(String username, String password, {String? name}) async {
    try {
      final isEmail = username.contains('@');
      final response = await _remote.loginChild(
        ChildLoginRequest(
          username: isEmail ? null : username,
          email: isEmail ? username : null,
          name: name,
          password: password,
        ),
      );
      final validationResult = _validateAndCreateSession(
        response: response,
        role: Role.child,
      );
      if (validationResult is ApiSuccess<Session>) {
        await _manager.saveChildSession(validationResult.data);
      }
      return validationResult;
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<TokenResponse>> refresh(Role role) async {
    final session = await _manager.getSession(role);
    if (session == null || session.refreshToken.isEmpty) {
      return const ApiFailure(
        ApiError(
          code: 'AUTHENTICATION_REQUIRED',
          message: 'No refresh token available for role.',
          httpStatus: 401,
          type: ApiErrorType.authentication,
        ),
      );
    }

    try {
      final req = TokenRefreshRequest(refreshToken: session.refreshToken);
      final response = role == Role.parent
          ? await _remote.refreshToken(req)
          : await _remote.refreshChildToken(req);

      if (response.token.isEmpty || response.refreshToken.isEmpty) {
        return const ApiFailure(
          ApiError(
            code: 'VALIDATION_ERROR',
            message: 'Refresh returned empty token pair.',
            httpStatus: 422,
            type: ApiErrorType.decode,
          ),
        );
      }

      await _manager.updateTokens(
        role,
        response.token,
        response.refreshToken,
        expiresInSeconds: response.expiresIn,
      );

      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<dynamic>> restoreProfile(Role role) async {
    try {
      if (role == Role.parent) {
        final profile = await _remote.getParentProfile();
        return ApiSuccess(profile);
      } else {
        final profile = await _remote.getChildProfile();
        return ApiSuccess(profile);
      }
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<LogoutResponse>> logout(Role role) async {
    DioException? serverException;
    LogoutResponse? logoutResponse;

    try {
      if (role == Role.parent) {
        logoutResponse = await _remote.logout();
      } else {
        logoutResponse = await _remote.logoutChild();
      }
    } on DioException catch (e) {
      serverException = e;
    } catch (_) {
      // Catch any unexpected exception during network call
    } finally {
      // Regardless of server outcome, always clear local credentials per text.md §7 & §9
      await _manager.clear(role);
      SessionEventBus.emit(LoggedOut(role));
    }

    if (serverException != null) {
      return ApiFailure(ApiErrorMapper.fromDioException(serverException));
    }

    return ApiSuccess(logoutResponse ?? const LogoutResponse(message: 'Local logout completed'));
  }

  @override
  Future<void> clearLocalSession(Role role) async {
    await _manager.clear(role);
    SessionEventBus.emit(LoggedOut(role));
  }
}
