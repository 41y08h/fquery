import 'package:fquery_core/src/query.dart';

/// Categorizes lifecycle and inspection events recorded by [QueryCache].
enum QueryCacheEventType {
  /// A new cache entry was initialized for a query key.
  queryCreated,

  /// A query observer attached to a cache entry.
  observerAdded,

  /// A query observer detached from a cache entry.
  observerRemoved,

  /// A query fetch began.
  fetchStarted,

  /// A query fetch or manual update succeeded.
  fetchSuccess,

  /// A query fetch or refetch failed.
  fetchError,

  /// An in-flight query fetch was cancelled.
  fetchCancelled,

  /// A query was marked as invalidated.
  queryInvalidated,

  /// A query was reset back to its initial state.
  queryReset,

  /// A query entry was removed or garbage collected from the cache.
  queryRemoved,

  /// A query was enabled via DevTools inspection controls.
  queryEnabled,

  /// A query was disabled via DevTools inspection controls.
  queryDisabled,

  /// Cached query data was edited directly via DevTools inspection helpers.
  queryDataUpdated,

  /// A DevTools loading or error simulation began.
  simulationStarted,

  /// A DevTools loading or error simulation was restored.
  simulationRestored,

  /// A mutation execution started.
  mutationStarted,

  /// A mutation execution completed successfully.
  mutationSuccess,

  /// A mutation execution failed with an error.
  mutationError,

  /// A mutation state was reset to idle.
  mutationReset,
}

/// Chronological event snapshot recorded by [QueryCache] for DevTools timelines.
class QueryCacheEvent {
  /// Monotonic event identifier unique within the [QueryCache] instance.
  final int id;

  /// Type of lifecycle event that occurred.
  final QueryCacheEventType type;

  /// Timestamp recorded when the event fired.
  final DateTime timestamp;

  /// Query key associated with the event, if applicable.
  final QueryKey? queryKey;

  /// Mutation label associated with the event, if applicable.
  final String? mutationLabel;

  /// Mutation observer identifier associated with the event, if applicable.
  final int? mutationId;

  /// Optional concise details describing the transition.
  final String? summary;

  /// Whether this event represents an error condition.
  final bool isError;

  /// Creates an immutable [QueryCacheEvent].
  const QueryCacheEvent({
    required this.id,
    required this.type,
    required this.timestamp,
    this.queryKey,
    this.mutationLabel,
    this.mutationId,
    this.summary,
    this.isError = false,
  });
}
