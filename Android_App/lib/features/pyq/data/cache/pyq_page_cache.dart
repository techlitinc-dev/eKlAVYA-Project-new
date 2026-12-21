import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../datasources/pyq_remote_data_source.dart';
import '../dtos/pyq_dtos.dart';

/// In-memory `AsyncValue` cache keyed by [PyqQuery.cacheKey] with a 60 s TTL
/// (`F042` / Task 10.2), invalidated after a practice submission.
class PyqPageCache {
  PyqPageCache({
    this.ttl = const Duration(seconds: 60),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _clock;
  final Map<String, ({DateTime cachedAt, AsyncValue<PyqListResponseDto> value})>
      _entries = {};

  AsyncValue<PyqListResponseDto>? get(PyqQuery query) {
    final key = query.cacheKey;
    final entry = _entries[key];
    if (entry == null) return null;

    if (_clock().difference(entry.cachedAt) >= ttl) {
      _entries.remove(key);
      return null;
    }
    return entry.value;
  }

  void put(PyqQuery query, AsyncValue<PyqListResponseDto> value) {
    if (!value.hasValue) return;
    _entries[query.cacheKey] = (cachedAt: _clock(), value: value);
  }

  void invalidateAll() => _entries.clear();

  int get length => _entries.length;
}
