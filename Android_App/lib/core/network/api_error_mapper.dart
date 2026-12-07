import 'package:dio/dio.dart';
import 'api_error.dart';

/// Maps backend responses and Dio exceptions into typed [ApiError] instances
/// per Phase 04 text.md §5.
class ApiErrorMapper {
  ApiErrorMapper._();

  /// Maps a [DioException] into an [ApiError] retaining HTTP status and X-Request-Id.
  static ApiError fromDioException(DioException exception) {
    final response = exception.response;
    final headerRequestId = response?.headers.value('x-request-id');

    switch (exception.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiError(
          code: 'NETWORK_UNAVAILABLE',
          type: ApiErrorType.network,
          httpStatus: 0,
          requestId: headerRequestId,
          message: 'Connection timed out. Please check your network and retry.',
        );

      case DioExceptionType.connectionError:
        return ApiError(
          code: 'NETWORK_UNAVAILABLE',
          type: ApiErrorType.network,
          httpStatus: 0,
          requestId: headerRequestId,
          message: 'Unable to connect to the server. Please check your network connection.',
        );

      case DioExceptionType.badResponse:
        if (response != null) {
          return fromResponse(
            statusCode: response.statusCode,
            data: response.data,
            headerRequestId: headerRequestId,
          );
        }
        return ApiError(
          code: 'INTERNAL_ERROR',
          type: ApiErrorType.server,
          httpStatus: 500,
          requestId: headerRequestId,
          message: 'Received invalid server response.',
        );

      case DioExceptionType.cancel:
        return ApiError(
          code: 'REQUEST_CANCELLED',
          type: ApiErrorType.unknown,
          httpStatus: 0,
          requestId: headerRequestId,
          message: 'Request was cancelled.',
        );

      case DioExceptionType.badCertificate:
        return ApiError(
          code: 'NETWORK_UNAVAILABLE',
          type: ApiErrorType.network,
          httpStatus: 0,
          requestId: headerRequestId,
          message: 'Security certificate validation failed.',
        );

      case DioExceptionType.unknown:
        if (exception.error is FormatException || exception.error is TypeError) {
          return ApiError(
            code: 'INTERNAL_ERROR',
            type: ApiErrorType.decode,
            httpStatus: response?.statusCode ?? 0,
            requestId: headerRequestId,
            message: 'Failed to decode server response contract.',
            details: exception.error.toString(),
          );
        }
        return ApiError(
          code: 'NETWORK_UNAVAILABLE',
          type: ApiErrorType.network,
          httpStatus: 0,
          requestId: headerRequestId,
          message: exception.message ?? 'An unexpected network error occurred.',
          details: exception.error?.toString(),
        );
    }
  }

  /// Parses error payloads matching any of the 3 backend error envelopes per text.md §5:
  /// 1. Legacy `/api/*`: FastAPI `HTTPException` body: `{"detail": "<string>"}` or `{"detail": [...]}`
  /// 2. v1 `/api/v1/*`: `{"error": {"code", "message", "details", "request_id"}}`
  /// 3. Global catch-all: `{"success": false, "error": {...}}`
  static ApiError fromResponse({
    required int? statusCode,
    required dynamic data,
    String? headerRequestId,
  }) {
    String? message;
    String? code;
    dynamic details;
    String? requestId = headerRequestId;
    final status = statusCode ?? 0;

    if (data is Map<String, dynamic> || data is Map) {
      final map = Map<String, dynamic>.from(data as Map);

      // Envelope 3: {"success": false, "error": {"type": "...", "message": "..."}}
      if (map.containsKey('success') && map['success'] == false && map.containsKey('error')) {
        if (map['error'] is Map) {
          final errObj = Map<String, dynamic>.from(map['error'] as Map);
          message = errObj['message']?.toString();
          code = errObj['code']?.toString() ?? errObj['type']?.toString();
          details = errObj['details'];
          requestId = errObj['request_id']?.toString() ?? requestId;
        } else {
          message = map['error']?.toString();
        }
      }
      // Envelope 1: {"error": {"code", "message", "details", "request_id"}}
      else if (map.containsKey('error') && map['error'] is Map) {
        final errObj = Map<String, dynamic>.from(map['error'] as Map);
        message = errObj['message']?.toString();
        code = errObj['code']?.toString() ?? errObj['type']?.toString();
        details = errObj['details'];
        requestId = errObj['request_id']?.toString() ?? requestId;
      }
      // Envelope 2: FastAPI {"detail": "..."} or {"detail": [{"loc": [...], "msg": "..."}]}
      else if (map.containsKey('detail')) {
        final detailVal = map['detail'];
        if (detailVal is String) {
          message = detailVal;
        } else if (detailVal is List) {
          details = detailVal;
          final msgs = detailVal
              .whereType<Map>()
              .map((d) => d['msg']?.toString() ?? '')
              .where((m) => m.isNotEmpty)
              .join('; ');
          message = msgs.isNotEmpty ? msgs : 'Validation error occurred';
        } else {
          message = detailVal.toString();
        }
      }
      // Direct message field
      else if (map.containsKey('message')) {
        message = map['message']?.toString();
      }
    } else if (data is String && data.trim().isNotEmpty) {
      message = data.trim();
    }

    final type = _typeFromStatusCode(status);
    code ??= _codeFromStatusCode(status);
    message ??= _defaultMessageForStatus(status);

    return ApiError(
      code: code,
      message: message,
      httpStatus: status,
      type: type,
      details: details,
      requestId: requestId,
      statusCode: status > 0 ? status : null,
    );
  }

  static String _codeFromStatusCode(int status) {
    return switch (status) {
      400 => 'VALIDATION_ERROR',
      401 => 'AUTHENTICATION_REQUIRED',
      403 => 'PERMISSION_DENIED',
      404 => 'NOT_FOUND',
      409 => 'RESOURCE_CONFLICT',
      422 => 'VALIDATION_ERROR',
      429 => 'RATE_LIMITED',
      500 => 'INTERNAL_ERROR',
      503 => 'PROVIDER_UNAVAILABLE',
      0 => 'NETWORK_UNAVAILABLE',
      _ => 'INTERNAL_ERROR',
    };
  }

  static ApiErrorType _typeFromStatusCode(int status) {
    return switch (status) {
      401 => ApiErrorType.authentication,
      403 => ApiErrorType.authorization,
      404 => ApiErrorType.notFound,
      409 => ApiErrorType.conflict,
      400 || 422 => ApiErrorType.validation,
      429 => ApiErrorType.rateLimit,
      500 || 502 || 503 || 504 => ApiErrorType.server,
      0 => ApiErrorType.network,
      _ => ApiErrorType.unknown,
    };
  }

  static String _defaultMessageForStatus(int status) {
    return switch (status) {
      401 => 'Authentication required.',
      403 => 'Access denied.',
      404 => 'Requested resource not found.',
      409 => 'Resource conflict occurred.',
      422 || 400 => 'Invalid request data.',
      429 => 'Too many requests. Please wait and try again.',
      500 || 502 || 503 || 504 => 'Server error encountered. Please try again later.',
      0 => 'Network connection unavailable.',
      _ => 'Unexpected error occurred ($status).',
    };
  }
}
