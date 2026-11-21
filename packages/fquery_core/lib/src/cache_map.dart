import 'dart:async';

import 'package:fquery_core/src/observer.dart';
import 'package:fquery_core/src/query.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
part 'cache_map.freezed.dart';

/// Internal container stored in [QueryCache] for a cached query.
///
/// Holds the current [query] state, the set of active [observers] currently
/// subscribed to this query, its effective [cacheDuration], and any active
/// garbage collection [gcTimer].
@freezed
abstract class CacheMap with _$CacheMap {
  const CacheMap._();

  /// Creates a new [CacheMap] entry.
  const factory CacheMap({
    /// Active observers subscribed to this query.
    @Default({}) Set<Observer> observers,

    /// Active timer scheduled to garbage collect this query when it has no observers.
    Timer? gcTimer,

    /// Duration after which an unused query is removed from the cache.
    required Duration cacheDuration,

    /// The current state snapshot of the query.
    required Query query,
  }) = _CacheMap;
}
