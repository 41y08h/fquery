import 'package:clock/clock.dart';
import 'package:fquery_core/src/query.dart';

/// Read-only inspection snapshot of a single entry stored in [QueryCache].
class QueryCacheEntry {
  /// The query key identifying this cache entry.
  final QueryKey key;

  /// The current state snapshot of the cached query.
  final Query query;

  /// The number of active (non-disposed) observers subscribed to [key].
  final int observerCount;

  /// The number of active observers that currently have fetching enabled.
  final int enabledObserverCount;

  /// The shortest `staleDuration` among active observers, or `null` when
  /// [observerCount] is zero.
  final Duration? staleDuration;

  /// The duration unused cached data is kept before garbage collection.
  final Duration cacheDuration;

  /// Whether a garbage collection timer is currently active for this entry.
  final bool isGcScheduled;

  /// Whether DevTools is currently simulating a loading state for this entry.
  final bool isSimulatedLoading;

  /// Whether DevTools is currently simulating an error state for this entry.
  final bool isSimulatedError;

  /// Creates an immutable cache entry snapshot for inspection.
  const QueryCacheEntry({
    required this.key,
    required this.query,
    required this.observerCount,
    required this.enabledObserverCount,
    required this.staleDuration,
    required this.cacheDuration,
    required this.isGcScheduled,
    this.isSimulatedLoading = false,
    this.isSimulatedError = false,
  });

  /// Whether at least one observer is currently watching this cache entry.
  bool get isActive => observerCount > 0;

  /// Returns whether this entry is considered stale at [at] (defaults to `clock.now()`).
  ///
  /// Returns `true` if [query] is invalidated, has no `dataUpdatedAt`, or has
  /// reached/passed `dataUpdatedAt + staleDuration`. Returns `false` when
  /// [staleDuration] is `null` (inactive) and the entry is not invalidated.
  bool isStale([DateTime? at]) {
    if (query.isInvalidated) return true;
    final duration = staleDuration;
    if (duration == null) return false;
    final updatedAt = query.dataUpdatedAt;
    if (updatedAt == null) return true;
    final now = at ?? clock.now();
    return !updatedAt.add(duration).isAfter(now);
  }
}
