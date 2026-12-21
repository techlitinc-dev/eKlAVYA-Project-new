import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_error_mapper.dart';

void main() {
  group('ApiErrorMapper', () {
    test('parses Envelope 1 (v1 error shape with code, message, details, request_id)', () {
      final payload = {
        'error': {
          'code': 'INVALID_CREDENTIALS',
          'message': 'Invalid username or password',
          'details': {'field': 'password'},
          'request_id': 'req_abc123',
        }
      };

      final error = ApiErrorMapper.fromResponse(statusCode: 401, data: payload);

      expect(error.type, ApiErrorType.authentication);
      expect(error.message, 'Invalid username or password');
      expect(error.code, 'INVALID_CREDENTIALS');
      expect(error.details, {'field': 'password'});
      expect(error.requestId, 'req_abc123');
      expect(error.statusCode, 401);
    });

    test('parses Envelope 2 (FastAPI detail string)', () {
      final payload = {'detail': 'User with this email not found'};

      final error = ApiErrorMapper.fromResponse(statusCode: 404, data: payload);

      expect(error.type, ApiErrorType.notFound);
      expect(error.message, 'User with this email not found');
      expect(error.statusCode, 404);
    });

    test('parses Envelope 2 (FastAPI validation error list)', () {
      final payload = {
        'detail': [
          {
            'loc': ['body', 'email'],
            'msg': 'value is not a valid email address',
            'type': 'value_error.email',
          }
        ]
      };

      final error = ApiErrorMapper.fromResponse(statusCode: 422, data: payload);

      expect(error.type, ApiErrorType.validation);
      expect(error.message, contains('value is not a valid email address'));
      expect(error.statusCode, 422);
    });

    test('parses Envelope 3 (Legacy success:false error object)', () {
      final payload = {
        'success': false,
        'error': {
          'type': 'RATE_LIMIT_EXCEEDED',
          'message': 'Exceeded daily diagnostic test quota',
        }
      };

      final error = ApiErrorMapper.fromResponse(statusCode: 429, data: payload);

      expect(error.type, ApiErrorType.rateLimit);
      expect(error.message, 'Exceeded daily diagnostic test quota');
      expect(error.code, 'RATE_LIMIT_EXCEEDED');
      expect(error.statusCode, 429);
    });

    test('parses plain text error body', () {
      final error = ApiErrorMapper.fromResponse(
        statusCode: 503,
        data: 'Service Temporarily Unavailable',
      );

      expect(error.type, ApiErrorType.server);
      expect(error.message, 'Service Temporarily Unavailable');
      expect(error.statusCode, 503);
    });

    test('maps Dio connection timeout into network ApiError', () {
      final dioException = DioException(
        requestOptions: RequestOptions(path: '/api/test'),
        type: DioExceptionType.connectionTimeout,
      );

      final error = ApiErrorMapper.fromDioException(dioException);

      expect(error.type, ApiErrorType.network);
      expect(error.message, contains('Connection timed out'));
    });

    test('maps Dio connection error into network ApiError', () {
      final dioException = DioException(
        requestOptions: RequestOptions(path: '/api/test'),
        type: DioExceptionType.connectionError,
      );

      final error = ApiErrorMapper.fromDioException(dioException);

      expect(error.type, ApiErrorType.network);
      expect(error.code, equals('NETWORK_UNAVAILABLE'));
      expect(error.httpStatus, equals(0));
      expect(error.message, contains('Unable to connect'));
    });

    test('extracts X-Request-Id from DioException response headers', () {
      final dioException = DioException(
        requestOptions: RequestOptions(path: '/api/auth/me'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/api/auth/me'),
          statusCode: 401,
          headers: Headers.fromMap({
            'x-request-id': ['req_xyz_789'],
          }),
          data: {'detail': 'Invalid authentication token'},
        ),
      );

      final error = ApiErrorMapper.fromDioException(dioException);

      expect(error.httpStatus, equals(401));
      expect(error.code, equals('AUTHENTICATION_REQUIRED'));
      expect(error.message, equals('Invalid authentication token'));
      expect(error.requestId, equals('req_xyz_789'));
    });

    test('maps decode FormatException to INTERNAL_ERROR and decode type', () {
      final dioException = DioException(
        requestOptions: RequestOptions(path: '/api/auth/me'),
        type: DioExceptionType.unknown,
        error: const FormatException('Unexpected character'),
      );

      final error = ApiErrorMapper.fromDioException(dioException);

      expect(error.type, equals(ApiErrorType.decode));
      expect(error.code, equals('INTERNAL_ERROR'));
      expect(error.message, contains('Failed to decode server response contract'));
    });

    test('maps legacy status codes to expected normative codes per text.md §5', () {
      final e400 = ApiErrorMapper.fromResponse(statusCode: 400, data: {});
      expect(e400.code, equals('VALIDATION_ERROR'));

      final e401 = ApiErrorMapper.fromResponse(statusCode: 401, data: {});
      expect(e401.code, equals('AUTHENTICATION_REQUIRED'));

      final e403 = ApiErrorMapper.fromResponse(statusCode: 403, data: {});
      expect(e403.code, equals('PERMISSION_DENIED'));

      final e404 = ApiErrorMapper.fromResponse(statusCode: 404, data: {});
      expect(e404.code, equals('NOT_FOUND'));

      final e409 = ApiErrorMapper.fromResponse(statusCode: 409, data: {});
      expect(e409.code, equals('RESOURCE_CONFLICT'));

      final e422 = ApiErrorMapper.fromResponse(statusCode: 422, data: {});
      expect(e422.code, equals('VALIDATION_ERROR'));

      final e429 = ApiErrorMapper.fromResponse(statusCode: 429, data: {});
      expect(e429.code, equals('RATE_LIMITED'));

      final e500 = ApiErrorMapper.fromResponse(statusCode: 500, data: {});
      expect(e500.code, equals('INTERNAL_ERROR'));

      final e503 = ApiErrorMapper.fromResponse(statusCode: 503, data: {});
      expect(e503.code, equals('PROVIDER_UNAVAILABLE'));
    });

    group('HTTP 429 Retry-After parsing', () {
      test('parses integer delta-seconds from DioException header', () {
        final dioException = DioException(
          requestOptions: RequestOptions(path: '/api/ai/doubt'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/api/ai/doubt'),
            statusCode: 429,
            headers: Headers.fromMap({
              'retry-after': ['45'],
              'x-request-id': ['req_rl_42'],
            }),
            data: {
              'error': {
                'code': 'RATE_LIMITED',
                'message': 'Too many requests',
              }
            },
          ),
        );

        final error = ApiErrorMapper.fromDioException(dioException);

        expect(error.type, equals(ApiErrorType.rateLimit));
        expect(error.code, equals('RATE_LIMITED'));
        expect(error.retryAfterSeconds, equals(45));
        expect(error.retryAfter, equals(const Duration(seconds: 45)));
        expect(error.requestId, equals('req_rl_42'));
      });

      test('parses IMF-fixdate, RFC 850, and asctime HTTP-date headers', () {
        final fixedNow = DateTime.utc(2026, 10, 21, 7, 27, 0);

        // IMF-fixdate (+60s)
        final imfError = ApiErrorMapper.fromResponse(
          statusCode: 429,
          data: const {},
          headerRetryAfter: 'Wed, 21 Oct 2026 07:28:00 GMT',
          now: fixedNow,
        );
        expect(imfError.retryAfterSeconds, equals(60));
        expect(imfError.retryAfter, equals(const Duration(seconds: 60)));

        // Past HTTP-date clamps to 0 seconds
        final pastError = ApiErrorMapper.fromResponse(
          statusCode: 429,
          data: const {},
          headerRetryAfter: 'Wed, 21 Oct 2026 07:25:00 GMT',
          now: fixedNow,
        );
        expect(pastError.retryAfterSeconds, equals(0));
        expect(pastError.retryAfter, equals(Duration.zero));

        // RFC 850 & asctime parsing
        expect(
          ApiErrorMapper.parseRetryAfterSeconds(
            'Thursday, 21-Oct-26 07:28:30 GMT',
            now: fixedNow,
          ),
          equals(90),
        );
        expect(
          ApiErrorMapper.parseRetryAfterSeconds(
            'Wed Oct 21 07:29:00 2026',
            now: fixedNow,
          ),
          equals(120),
        );
      });

      test('ignores negative, blank, or malformed Retry-After values', () {
        expect(ApiErrorMapper.parseRetryAfterSeconds(null), isNull);
        expect(ApiErrorMapper.parseRetryAfterSeconds('   '), isNull);
        expect(ApiErrorMapper.parseRetryAfterSeconds('-5'), isNull);
        expect(ApiErrorMapper.parseRetryAfterSeconds('not-a-date'), isNull);
      });
    });
  });
}

