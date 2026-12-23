import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_error.dart';

/// Top-level convenience wrapper matching Phase 03 Task 3.1 `mapDioException`.
ApiError mapDioException(DioException exception) => ApiErrorMapper.fromDioException(exception);

/// Maps backend responses and Dio exceptions into typed [ApiError] instances
/// per Phase 04 text.md §5.
class ApiErrorMapper {
  ApiErrorMapper._();

  /// Convenience alias for [fromDioException].
  static ApiError mapDioException(DioException exception) => fromDioException(exception);

  static const Map<String, int> _months = <String, int>{
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  /// Parses an HTTP `Retry-After` header value (RFC 9110 §10.2.3) supporting
  /// non-negative integer delta-seconds and HTTP-date strings (IMF-fixdate,
  /// RFC 850, and asctime), returning `null` if [rawHeader] is absent or invalid.
  static int? parseRetryAfterSeconds(
    String? rawHeader, {
    @visibleForTesting DateTime? now,
  }) {
    if (rawHeader == null) return null;
    final trimmed = rawHeader.trim();
    if (trimmed.isEmpty) return null;

    // Format 1: delay-seconds (1*DIGIT)
    if (RegExp(r'^-?\d+$').hasMatch(trimmed)) {
      final seconds = int.tryParse(trimmed);
      if (seconds == null || seconds < 0) return null;
      return seconds;
    }

    // Format 2: HTTP-date
    final parsedDate = _tryParseHttpDate(trimmed);
    if (parsedDate == null) return null;

    final clockNow = (now ?? DateTime.now()).toUtc();
    final delta = parsedDate.difference(clockNow).inSeconds;
    return delta <= 0 ? 0 : delta;
  }

  static DateTime? _tryParseHttpDate(String value) {
    // IMF-fixdate: "Wed, 21 Oct 2026 07:28:00 GMT"
    final imfMatch = RegExp(
      r'^[A-Za-z]{3},\s+(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+GMT$',
    ).firstMatch(value);
    if (imfMatch != null) {
      final day = int.tryParse(imfMatch.group(1)!);
      final month = _months[imfMatch.group(2)!.toLowerCase()];
      final year = int.tryParse(imfMatch.group(3)!);
      final hour = int.tryParse(imfMatch.group(4)!);
      final minute = int.tryParse(imfMatch.group(5)!);
      final second = int.tryParse(imfMatch.group(6)!);
      return _buildUtcDate(year, month, day, hour, minute, second);
    }

    // RFC 850: "Sunday, 06-Nov-94 08:49:37 GMT"
    final rfc850Match = RegExp(
      r'^[A-Za-z]+,\s+(\d{2})-([A-Za-z]{3})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})\s+GMT$',
    ).firstMatch(value);
    if (rfc850Match != null) {
      final day = int.tryParse(rfc850Match.group(1)!);
      final month = _months[rfc850Match.group(2)!.toLowerCase()];
      final twoDigitYear = int.tryParse(rfc850Match.group(3)!);
      final year = twoDigitYear == null
          ? null
          : (twoDigitYear >= 70 ? 1900 + twoDigitYear : 2000 + twoDigitYear);
      final hour = int.tryParse(rfc850Match.group(4)!);
      final minute = int.tryParse(rfc850Match.group(5)!);
      final second = int.tryParse(rfc850Match.group(6)!);
      return _buildUtcDate(year, month, day, hour, minute, second);
    }

    // ANSI C asctime(): "Sun Nov  6 08:49:37 1994"
    final asctimeMatch = RegExp(
      r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+(\d{4})$',
    ).firstMatch(value);
    if (asctimeMatch != null) {
      final month = _months[asctimeMatch.group(1)!.toLowerCase()];
      final day = int.tryParse(asctimeMatch.group(2)!);
      final hour = int.tryParse(asctimeMatch.group(3)!);
      final minute = int.tryParse(asctimeMatch.group(4)!);
      final second = int.tryParse(asctimeMatch.group(5)!);
      final year = int.tryParse(asctimeMatch.group(6)!);
      return _buildUtcDate(year, month, day, hour, minute, second);
    }

    return null;
  }

  static DateTime? _buildUtcDate(
    int? year,
    int? month,
    int? day,
    int? hour,
    int? minute,
    int? second,
  ) {
    if (year == null ||
        month == null ||
        day == null ||
        hour == null ||
        minute == null ||
        second == null) {
      return null;
    }
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    if (hour > 23 || minute > 59 || second > 59) return null;
    final dt = DateTime.utc(year, month, day, hour, minute, second);
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return dt;
  }

  /// Maps a [DioException] into an [ApiError] retaining HTTP status and X-Request-Id.
  static ApiError fromDioException(DioException exception) {
    final response = exception.response;
    final headerRequestId = response?.headers.value('x-request-id');
    final headerRetryAfter = response?.headers.value('retry-after');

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
            headerRetryAfter: headerRetryAfter,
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
    String? headerRetryAfter,
    @visibleForTesting DateTime? now,
  }) {
    String? message;
    String? code;
    dynamic details;
    String? requestId = headerRequestId;
    final status = statusCode ?? 0;
    final retryAfterSeconds = (status == 429 || status == 503)
        ? parseRetryAfterSeconds(headerRetryAfter, now: now)
        : null;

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
      final trimmed = data.trim();
      final isHtml = RegExp(
        r'^\s*<(?:!doctype|html|head|body)\b',
        caseSensitive: false,
      ).hasMatch(trimmed);
      if (!isHtml) {
        message = trimmed;
      }
    }

    final normalizedCode = code?.trim().toUpperCase();
    final type = normalizedCode == 'MAINTENANCE_MODE'
        ? ApiErrorType.maintenanceMode
        : _typeFromStatusCode(status);
    code ??= _codeFromStatusCode(status);
    message ??= _defaultMessageForStatus(status);

    return ApiError(
      code: code,
      message: message,
      httpStatus: status,
      type: type,
      details: details,
      requestId: requestId,
      retryAfterSeconds: retryAfterSeconds,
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
