import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../design_system/components/ai_fallback_badge.dart';
import 'api_error.dart';
import 'api_error_mapper.dart';

/// One parsed SSE event from a `text/event-stream` response.
class SseEvent {
  const SseEvent({
    required this.stage,
    required this.delta,
    this.mock = false,
  });

  final String stage; // analyzing | reasoning | solution
  final String delta;
  final bool mock;
}

/// Shared chunked-SSE parser (design.md §3.6 / NFR-4 / Phase 09 Task 9.4).
///
/// Consumes `POST` responses of the form `data: {json}\n\n`, tolerates
/// chunk boundaries splitting a line mid-event (carry-over buffer), stops on
/// `data: [DONE]`, supports [CancelToken] abort, and maps transport/provider
/// errors to [AppError].
class SseClient {
  SseClient({required Dio dio}) : _dio = dio;

  final Dio _dio;

  SseEvent? _parseLine(String rawLine, {required void Function() onDone}) {
    final line = rawLine.trim();
    if (!line.startsWith('data:')) return null;
    final payload = line.substring(5).trim();
    if (payload.isEmpty) return null;
    if (payload == '[DONE]') {
      onDone();
      return null;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } catch (_) {
      // Ignore malformed JSON frames cleanly.
      return null;
    }
    if (decoded is! Map) return null;

    final map = Map<String, dynamic>.from(decoded);
    final stage = map['stage']?.toString() ?? '';
    final err = map['error']?.toString();
    if ((err != null && err.isNotEmpty) || stage == 'error') {
      throw AppError(
        code: map['code']?.toString() ?? 'AI_PROVIDER_ERROR',
        message: err ??
            map['delta']?.toString() ??
            'Doubt solver stream failed on provider.',
        httpStatus: 503,
        type: ApiErrorType.server,
      );
    }

    return SseEvent(
      stage: stage,
      delta: map['delta']?.toString() ?? '',
      mock: isAiFallbackPayload(map),
    );
  }

  Stream<SseEvent> streamEvents({
    required String path,
    required Map<String, dynamic> body,
    CancelToken? cancelToken,
  }) async* {
    final Response<ResponseBody> response;
    try {
      response = await _dio.post<ResponseBody>(
        path,
        data: body,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: const {'Accept': 'text/event-stream'},
        ),
      );
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    } catch (e) {
      throw AppError(
        code: 'SSE_CONNECTION_FAILED',
        message: e.toString(),
        type: ApiErrorType.network,
      );
    }

    final stream = response.data?.stream;
    if (stream == null) {
      throw const AppError(
        code: 'EMPTY_SSE_STREAM',
        message: 'Empty response stream received from AI Doubt Solver.',
        type: ApiErrorType.decode,
      );
    }

    var buffer = '';
    var doneReceived = false;

    try {
      await for (final chunk
          in utf8.decoder.bind(stream.cast<List<int>>())) {
        if (cancelToken?.isCancelled == true) return;
        buffer += chunk.replaceAll('\r\n', '\n');
        final lines = buffer.split('\n');
        buffer = lines.last;

        for (var i = 0; i < lines.length - 1; i++) {
          final event = _parseLine(
            lines[i],
            onDone: () => doneReceived = true,
          );
          if (doneReceived) return;
          if (event != null) yield event;
        }
      }

      if (!doneReceived && buffer.trim().isNotEmpty) {
        final trailing = _parseLine(
          buffer,
          onDone: () => doneReceived = true,
        );
        if (trailing != null && !doneReceived) {
          yield trailing;
        }
      }
    } on AppError {
      rethrow;
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    } catch (e) {
      throw AppError(
        code: 'SSE_STREAM_ERROR',
        message: e.toString(),
        type: ApiErrorType.network,
      );
    }
  }
}
