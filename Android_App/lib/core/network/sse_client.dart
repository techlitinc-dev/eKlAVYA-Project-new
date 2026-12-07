import 'dart:convert';

import 'package:dio/dio.dart';

/// One parsed SSE event from a `text/event-stream` response.
class SseEvent {
  const SseEvent({required this.stage, required this.delta});

  final String stage; // analyzing | reasoning | solution
  final String delta;
}

/// Shared chunked-SSE parser (design.md §3.6 / NFR-4).
///
/// Consumes `POST` responses of the form `data: {json}\n\n`, tolerates
/// chunk boundaries splitting a line mid-event (carry-over buffer), and
/// completes on `data: [DONE]`.
class SseClient {
  SseClient({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Stream<SseEvent> streamEvents({
    required String path,
    required Map<String, dynamic> body,
  }) async* {
    final response = await _dio.post<ResponseBody>(
      path,
      data: body,
      options: Options(
        responseType: ResponseType.stream,
        headers: {'Accept': 'text/event-stream'},
      ),
    );

    final stream = response.data!.stream;
    var buffer = '';

    await for (final chunk in utf8.decoder.bind(stream)) {
      buffer += chunk;
      final lines = buffer.split('\n');
      // Keep the last (possibly incomplete) line in the buffer.
      buffer = lines.last;
      for (var i = 0; i < lines.length - 1; i++) {
        final line = lines[i].trim();
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload == '[DONE]') return;
        try {
          final decoded = jsonDecode(payload) as Map<String, dynamic>;
          yield SseEvent(
            stage: decoded['stage']?.toString() ?? '',
            delta: decoded['delta']?.toString() ?? '',
          );
        } catch (_) {
          // ignore malformed event
        }
      }
    }
  }
}
