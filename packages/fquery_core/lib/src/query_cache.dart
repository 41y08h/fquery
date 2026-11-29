import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fquery_core/src/cache_map.dart';
import 'package:fquery_core/src/mutation.dart';
import 'package:fquery_core/src/mutation_cache_entry.dart';
import 'package:fquery_core/src/mutation_observer.dart';
import 'package:fquery_core/src/observer.dart';
import 'package:fquery_core/src/query.dart';
import 'package:fquery_core/src/query_cache_entry.dart';
import 'package:fquery_core/src/query_cache_event.dart';

enum _SimulationKind { loading, error }

/// A map of query keys to their corresponding queries.
typedef QueriesMap = Map<QueryKey, Query>;

/// Exception thrown when a query with the specified key is not found in the cache.
class QueryNotFoundException implements Exception {
  /// The query key that was not found.
  final QueryKey queryKey;

  /// The error message.
  final String message;

  /// Creates a new [QueryNotFoundException] instance.
  QueryNotFoundException(this.queryKey)
      : message = "Query with key '$queryKey' not found";

  @override
  String toString() => "QueryNotFoundException: $message";
}

typedef QueriesCacheMap = Map<QueryKey, CacheMap>;

/// Stores query state and coordinates notifications to query observers.
///
/// The cache is the central state container for queries. It can build, read,
/// update, invalidate, and remove cached query entries, and it garbage-collects
/// unused entries after their configured cache duration.
class QueryCache with Observable<QueryKey> {
  static const int _maxEvents = 200;
  static const int _maxInactiveMutations = 50;

  final QueriesCacheMap _queriesCacheMap = {};
  final List<void Function()> _inspectionListeners = [];
  final List<QueryCacheEvent> _events = [];
  final Map<MutationObserver, int> _mutationIds = Map.identity();
  final Map<int, MutationCacheEntry> _mutations = {};
  final Map<QueryKey, Query> _simulatedBackups = {};
  final Map<QueryKey, _SimulationKind> _activeSimulations = {};
  final Map<QueryKey, bool> _enabledOverrides = {};
  int _nextEventId = 1;
  int _nextMutationId = 1;

  /// Defaults applied to query observers when an option is omitted.
  final DefaultQueryOptions defaultQueryOptions;

  /// The queries currently stored in the cache.
  QueriesMap get queries => UnmodifiableMapView(
        Map.fromEntries(
          _queriesCacheMap.entries.map(
            (entry) => MapEntry(entry.key, entry.value.query),
          ),
        ),
      );

  /// Read-only inspection snapshots of all entries currently in the cache.
  List<QueryCacheEntry> get entries {
    return List<QueryCacheEntry>.unmodifiable(
      _queriesCacheMap.entries.map((entry) {
        final cacheMap = entry.value;
        final observers = cacheMap.observers;
        Duration? shortestStaleDuration;
        var enabledCount = 0;

        for (final observer in observers) {
          if (observer.enabled) {
            enabledCount++;
          }
          if (shortestStaleDuration == null ||
              observer.staleDuration < shortestStaleDuration) {
            shortestStaleDuration = observer.staleDuration;
          }
        }

        final simulation = _activeSimulations[entry.key];
        return QueryCacheEntry(
          key: entry.key,
          query: cacheMap.query,
          observerCount: observers.length,
          enabledObserverCount: enabledCount,
          staleDuration: shortestStaleDuration,
          cacheDuration: cacheMap.cacheDuration,
          isGcScheduled: cacheMap.gcTimer?.isActive ?? false,
          isSimulatedLoading: simulation == _SimulationKind.loading,
          isSimulatedError: simulation == _SimulationKind.error,
        );
      }),
    );
  }

  /// Chronological inspection events recorded by this cache, newest first.
  List<QueryCacheEvent> get events =>
      List<QueryCacheEvent>.unmodifiable(_events.reversed);

  /// Snapshots of active and recent mutations tracked by this cache, newest first.
  List<MutationCacheEntry> get mutations =>
      List<MutationCacheEntry>.unmodifiable(_mutations.values.toList().reversed);

  /// Clears all recorded inspection timeline [events].
  void clearEvents() {
    _events.clear();
    _notifyInspectionListeners();
  }

  /// Clears inactive (disposed) mutation entries from [mutations].
  void clearMutations() {
    _mutations.removeWhere((_, entry) => !entry.isActive);
    _notifyInspectionListeners();
  }

  void _recordEvent(
    QueryCacheEventType type, {
    QueryKey? queryKey,
    String? mutationLabel,
    int? mutationId,
    String? summary,
    bool isError = false,
  }) {
    _events.add(
      QueryCacheEvent(
        id: _nextEventId++,
        type: type,
        timestamp: clock.now(),
        queryKey: queryKey,
        mutationLabel: mutationLabel,
        mutationId: mutationId,
        summary: summary,
        isError: isError,
      ),
    );
    if (_events.length > _maxEvents) {
      _events.removeAt(0);
    }
  }

  /// Records a mutation state transition dispatched by [observer].
  void recordMutationDispatch(
    MutationObserver observer,
    MutationDispatchAction action,
  ) {
    if (action == MutationDispatchAction.reset &&
        !_mutationIds.containsKey(observer)) {
      return;
    }

    final id = _mutationIds[observer] ??
        _mutationIds.putIfAbsent(observer, () => _nextMutationId++);
    final entry = MutationCacheEntry(
      id: id,
      label: observer.debugLabel,
      status: observer.mutation.status,
      variables: observer.vars,
      data: observer.mutation.data,
      error: observer.mutation.error,
      submittedAt: observer.mutation.submittedAt,
      isActive: true,
    );
    _mutations[id] = entry;

    switch (action) {
      case MutationDispatchAction.mutate:
        _recordEvent(
          QueryCacheEventType.mutationStarted,
          mutationId: id,
          mutationLabel: entry.displayLabel,
          summary: observer.vars != null ? 'variables: ${observer.vars}' : null,
        );
      case MutationDispatchAction.success:
        _recordEvent(
          QueryCacheEventType.mutationSuccess,
          mutationId: id,
          mutationLabel: entry.displayLabel,
        );
      case MutationDispatchAction.error:
        _recordEvent(
          QueryCacheEventType.mutationError,
          mutationId: id,
          mutationLabel: entry.displayLabel,
          summary: observer.mutation.error?.toString(),
          isError: true,
        );
      case MutationDispatchAction.reset:
        _recordEvent(
          QueryCacheEventType.mutationReset,
          mutationId: id,
          mutationLabel: entry.displayLabel,
        );
    }

    _notifyInspectionListeners();
  }

  /// Marks a tracked [MutationObserver] as inactive upon disposal.
  void detachMutationObserver(MutationObserver observer) {
    final id = _mutationIds.remove(observer);
    if (id == null) return;
    final existing = _mutations[id];
    if (existing == null) return;
    _mutations[id] = MutationCacheEntry(
      id: existing.id,
      label: existing.label,
      status: existing.status,
      variables: existing.variables,
      data: existing.data,
      error: existing.error,
      submittedAt: existing.submittedAt,
      isActive: false,
    );
    _pruneInactiveMutations();
    _notifyInspectionListeners();
  }

  void _pruneInactiveMutations() {
    final inactiveIds = _mutations.values
        .where((m) => !m.isActive)
        .map((m) => m.id)
        .toList();
    if (inactiveIds.length <= _maxInactiveMutations) return;
    final removeCount = inactiveIds.length - _maxInactiveMutations;
    for (var i = 0; i < removeCount; i++) {
      _mutations.remove(inactiveIds[i]);
    }
  }

  /// Registers a [listener] invoked when cache entries, observers, or states change.
  void addInspectionListener(void Function() listener) {
    if (!_inspectionListeners.contains(listener)) {
      _inspectionListeners.add(listener);
    }
  }

  /// Unregisters a previously registered inspection [listener].
  void removeInspectionListener(void Function() listener) {
    _inspectionListeners.remove(listener);
  }

  void _notifyInspectionListeners() {
    if (_inspectionListeners.isEmpty) return;
    for (final listener in List<void Function()>.of(_inspectionListeners)) {
      listener();
    }
  }

  /// Creates a query cache with optional [defaultQueryOptions].
  QueryCache({DefaultQueryOptions? defaultQueryOptions})
      : defaultQueryOptions = defaultQueryOptions ??
            DefaultQueryOptions(
              enabled: true,
              refetchOnMount: RefetchOnMount.stale,
              staleDuration: Duration.zero,
              cacheDuration: const Duration(minutes: 5),
              refetchInterval: null,
              retryCount: 3,
              retryDelay: const Duration(seconds: 1, milliseconds: 500),
            );

  /// The single source of truth for how the cache data changes.
  Query<TData, TError> _reducer<TData, TError extends Exception>(
    Query<TData, TError> state,
    DispatchAction action,
    Object? data,
  ) {
    switch (action) {
      case DispatchAction.fetch:
        return state.copyWith(
          isFetching: true,
          status:
              state.dataUpdatedAt == null ? QueryStatus.loading : state.status,
          fetchMeta: data as FetchMeta?,
        );
      case DispatchAction.cancelFetch:
        return state.copyWith(isFetching: false, fetchMeta: null);
      case DispatchAction.error:
        return state.copyWith(
          status: QueryStatus.error,
          error: data as TError,
          errorUpdatedAt: clock.now(),
          isFetching: false,
          isInvalidated: false,
        );
      case DispatchAction.success:
        return state.copyWith(
          status: QueryStatus.success,
          error: null,
          data: data as TData,
          dataUpdatedAt: clock.now(),
          isFetching: false,
          isInvalidated: false,
          fetchMeta: null,
          isRefetchError: false,
        );
      case DispatchAction.invalidate:
        return state.copyWith(isInvalidated: true);
      case DispatchAction.refetchSequence:
        return state.copyWith(
          data: data as TData,
          dataUpdatedAt: clock.now(),
          isInvalidated: false,
          fetchMeta: null,
        );
      case DispatchAction.refetchError:
        return state.copyWith(
          isRefetchError: true,
          status: QueryStatus.error,
          error: data as TError,
          errorUpdatedAt: clock.now(),
          isFetching: false,
          isInvalidated: false,
        );
    }
  }

  /// Returns a query identified by the query key.
  Query<TData, TError> get<TData, TError extends Exception>(
      QueryKey<TData, TError> queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) {
      throw QueryNotFoundException(queryKey);
    }
    return cacheMap.query as Query<TData, TError>;
  }

  /// Removes a query from the cache.
  void _remove<TData, TError extends Exception>(Query<TData, TError> query) {
    _cancelGc(query.key);
    _simulatedBackups.remove(query.key);
    _activeSimulations.remove(query.key);
    _enabledOverrides.remove(query.key);
    final removed = _queriesCacheMap.remove(query.key);
    if (removed != null) {
      _recordEvent(
        QueryCacheEventType.queryRemoved,
        queryKey: query.key,
      );
      _notifyInspectionListeners();
    }
  }

  /// Returns an active DevTools `enabled` override for [queryKey], if any.
  bool? enabledOverrideFor(QueryKey queryKey) => _enabledOverrides[queryKey];

  /// Clears any DevTools `enabled` override for [queryKey].
  void clearEnabledOverride(QueryKey queryKey) {
    _enabledOverrides.remove(queryKey);
  }

  /// Returns the query identified by [queryKey].
  ///
  /// If the query does not already exist in the cache, it creates a new [Query]
  /// in the initial loading state and adds it to the cache.
  ///
  /// If [observer] is provided, it is registered as an active subscriber of this
  /// query, the query's effective cache duration is updated to the maximum of the
  /// existing duration and [observer]'s `cacheDuration`, and any pending garbage
  /// collection timer is cancelled.
  Query<TData, TError> build<TData, TError extends Exception>({
    required QueryKey<TData, TError> queryKey,
    Observer? observer,
  }) {
    late final Query<TData, TError> query;
    var shouldNotifyInspection = false;
    var createdNewEntry = false;
    var observerAdded = false;
    try {
      final cacheMap = _queriesCacheMap[queryKey];
      if (cacheMap == null) throw QueryNotFoundException(queryKey);

      query = cacheMap.query as Query<TData, TError>;

      observerAdded =
          observer != null && !cacheMap.observers.contains(observer);
      final nextCacheDuration = Duration(
        milliseconds: max(
          cacheMap.cacheDuration.inMilliseconds,
          observer?.cacheDuration.inMilliseconds ?? 0,
        ),
      );
      shouldNotifyInspection =
          observerAdded || nextCacheDuration != cacheMap.cacheDuration;

      final updatedObservers = (observer != null && observerAdded)
          ? {...cacheMap.observers, observer}
          : cacheMap.observers;
      _queriesCacheMap[queryKey] = cacheMap.copyWith(
        observers: updatedObservers,
        cacheDuration: nextCacheDuration,
        query: cacheMap.query,
      );
    } on QueryNotFoundException {
      query = Query(queryKey);
      _queriesCacheMap[queryKey] = CacheMap(
        observers: (observer == null) ? {} : {observer},
        cacheDuration:
            observer?.cacheDuration ?? defaultQueryOptions.cacheDuration,
        query: query,
      );
      shouldNotifyInspection = true;
      createdNewEntry = true;
    }
    _gcRoutine(queryKey);
    if (createdNewEntry) {
      _recordEvent(
        QueryCacheEventType.queryCreated,
        queryKey: queryKey,
        summary: observer != null ? 'observers: 1' : null,
      );
    } else if (observerAdded) {
      _recordEvent(
        QueryCacheEventType.observerAdded,
        queryKey: queryKey,
        summary: 'observers: ${_queriesCacheMap[queryKey]?.observers.length}',
      );
    }
    if (shouldNotifyInspection) {
      _notifyInspectionListeners();
    }

    return query;
  }

  void _gcRoutine(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    if (cacheMap.observers.isEmpty) {
      _scheduleGc(queryKey, cacheMap.cacheDuration);
    } else {
      _cancelGc(queryKey);
    }
  }

  /// Detaches [observer] and schedules garbage collection if it was the last one.
  void dismantle(Observer observer) {
    final cacheMap = _queriesCacheMap[observer.queryKey];
    if (cacheMap == null) return;

    final observers = Set<Observer>.from(cacheMap.observers);
    final removed = observers.remove(observer);

    _queriesCacheMap[observer.queryKey] = cacheMap.copyWith(
      observers: observers,
    );

    _gcRoutine(observer.queryKey);
    if (removed) {
      _recordEvent(
        QueryCacheEventType.observerRemoved,
        queryKey: observer.queryKey,
        summary: 'observers: ${observers.length}',
      );
      _notifyInspectionListeners();
    }
  }

  /// Dispatches an action to the reducer and notifies observers.
  void dispatch<TData, TError extends Exception>(
    QueryKey<TData, TError> queryKey,
    DispatchAction action,
    Object? data,
  ) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    try {
      _simulatedBackups.remove(queryKey);
      _activeSimulations.remove(queryKey);
      final query = _reducer(
        cacheMap.query,
        action,
        data,
      );
      _queriesCacheMap[queryKey] = cacheMap.copyWith(query: query);
      _recordDispatchEvent(queryKey, action, data);
      notifyObservers(scope: queryKey);
      _notifyInspectionListeners();
    } on QueryNotFoundException {
      return;
    }
  }

  void _recordDispatchEvent(
    QueryKey queryKey,
    DispatchAction action,
    Object? data,
  ) {
    switch (action) {
      case DispatchAction.fetch:
        _recordEvent(QueryCacheEventType.fetchStarted, queryKey: queryKey);
      case DispatchAction.success:
      case DispatchAction.refetchSequence:
        _recordEvent(QueryCacheEventType.fetchSuccess, queryKey: queryKey);
      case DispatchAction.error:
      case DispatchAction.refetchError:
        _recordEvent(
          QueryCacheEventType.fetchError,
          queryKey: queryKey,
          summary: data?.toString(),
          isError: true,
        );
      case DispatchAction.cancelFetch:
        _recordEvent(QueryCacheEventType.fetchCancelled, queryKey: queryKey);
      case DispatchAction.invalidate:
        _recordEvent(QueryCacheEventType.queryInvalidated, queryKey: queryKey);
    }
  }

  void _cancelGc(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    var timer = cacheMap.gcTimer;
    timer?.cancel();

    _queriesCacheMap[queryKey] = cacheMap.copyWith(gcTimer: null);
  }

  void _scheduleGc(QueryKey queryKey, Duration cacheDuration) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    final timer = cacheMap.gcTimer;
    if (timer != null && timer.isActive) return;

    void onGc() {
      final cacheMap = _queriesCacheMap[queryKey];
      if (cacheMap == null) return;
      _remove(cacheMap.query);
    }

    _queriesCacheMap[queryKey] = cacheMap.copyWith(
      gcTimer: Timer(cacheDuration, onGc),
    );
  }

  /// Sets cached query data identified by the given query key.
  ///
  /// If the query data doesn't exist already in the cache (which is why `previous` is nullable),
  /// it will be created. The type of returned data from the updater function
  /// must match the type of data stored in the cache.
  ///
  /// Example:
  /// ```dart
  /// cache.setQueryData<List<Post>, Exception>(['posts'], (previous) {
  ///   return previous?.map((post) {
  ///     return post.copyWith(title: "Updated Title");
  ///   }).toList() ?? <Post>[];
  /// });
  /// ```
  void setQueryData<TData, TError extends Exception>(
    RawQueryKey queryKey,
    TData Function(TData? previous) updater,
  ) {
    final query =
        build<TData, TError>(queryKey: QueryKey<TData, TError>(queryKey));
    dispatch(query.key, DispatchAction.success, updater(query.data));
  }

  /// Retrieves the query data for the given query key.
  TData? getQueryData<TData, TError extends Exception>(RawQueryKey queryKey) {
    try {
      final query = get<TData, TError>(QueryKey(queryKey));
      return query.data;
    } on QueryNotFoundException {
      return null;
    }
  }

  /// Marks matching queries as invalidated/stale.
  ///
  /// If an invalidated query has active observers, those observers will immediately
  /// refetch the latest data. If a query has no active observers, it will refetch
  /// upon the next observer mount.
  ///
  /// By default, queries are matched by prefix:
  /// - `['posts']` matches `['posts']`, `['posts', 1]`, and `['posts', {'id': 1}]`.
  /// - Passing `exact: true` matches only keys that are deeply equal to [key].
  ///
  /// Example:
  /// ```dart
  /// // Invalidate every query with a key starting with 'posts'
  /// cache.invalidateQueries(['posts']);
  ///
  /// // Invalidate only the exact key ['posts']
  /// cache.invalidateQueries(['posts'], exact: true);
  /// ```
  void invalidateQueries<TData, TError extends Exception>(
    RawQueryKey key, {
    bool exact = false,
  }) {
    // "No concurrent modification" error is probable
    // because we are not removing from the map
    // but just consistency with `removeQueries`
    final toInvalidate = <Query<TData, TError>>[];
    final targetKey = QueryKey(key);

    queries.forEach((queryKey, query) {
      if (exact) {
        if (queryKey == targetKey && query is Query<TData, TError>) {
          toInvalidate.add(query);
        }
      } else {
        final isPartialMatch = queryKey.raw.length >= key.length &&
            QueryKey(queryKey.raw.sublist(0, key.length)) == targetKey;

        if (isPartialMatch && query is Query<TData, TError>) {
          toInvalidate.add(query);
        }
      }
    });

    for (final query in toInvalidate) {
      dispatch(query.key, DispatchAction.invalidate, null);
    }
  }

  /// Removes or resets matching queries in the cache.
  ///
  /// Behavior:
  /// - **Active queries** (queries currently subscribed to by one or more active observers):
  ///   The query is rebuilt into its initial loading state (`data: null`, `error: null`,
  ///   `status: QueryStatus.loading`) and refetched immediately. This acts as a hard reset,
  ///   notifying all observers.
  /// - **Inactive queries** (queries with zero active observers):
  ///   The query is completely removed from the cache, and any pending garbage collection
  ///   timer is cancelled.
  ///
  /// Parameters:
  /// - [key]: The raw query key to match against.
  /// - [exact]: When `true`, matches only keys deeply equal to [key]. When `false` (default),
  ///   matches all keys that have [key] as a prefix.
  ///
  /// Example:
  /// ```dart
  /// // Remove or hard-reset all queries prefixed with 'posts'
  /// cache.removeQueries(['posts']);
  ///
  /// // Remove only the exact key ['posts', 42]
  /// cache.removeQueries(['posts', 42], exact: true);
  /// ```
  void removeQueries<TData, TError extends Exception>(
    RawQueryKey key, {
    bool exact = false,
  }) {
    // Concurrent modification error if we try to remove while iterating
    // so, collect first, remove once iteration is done
    final toRemove = <Query<TData, TError>>[]; // or correct type of queryKey
    final targetKey = QueryKey(key);

    queries.forEach((queryKey, query) {
      if (exact) {
        if (queryKey == targetKey && query is Query<TData, TError>) {
          toRemove.add(query);
        }
      } else {
        final isPartialMatch = queryKey.raw.length >= key.length &&
            QueryKey(queryKey.raw.sublist(0, key.length)) == targetKey;

        if (isPartialMatch && query is Query<TData, TError>) {
          toRemove.add(query);
        }
      }
    });

    for (final query in toRemove) {
      final cacheMap = _queriesCacheMap[query.key];
      if (cacheMap != null && cacheMap.observers.isNotEmpty) {
        _resetActiveEntry(cacheMap, triggerFetch: true);
      } else {
        _remove(query);
      }
    }
  }

  void _resetActiveEntry(CacheMap cacheMap, {required bool triggerFetch}) {
    final key = cacheMap.query.key;
    _simulatedBackups.remove(key);
    _activeSimulations.remove(key);

    final rebuiltQuery = cacheMap.query.copyWith(
      data: null,
      error: null,
      dataUpdatedAt: null,
      errorUpdatedAt: null,
      isFetching: false,
      status: QueryStatus.loading,
      isInvalidated: false,
      fetchMeta: null,
      isRefetchError: false,
    );
    _queriesCacheMap[key] = cacheMap.copyWith(query: rebuiltQuery);
    _recordEvent(QueryCacheEventType.queryReset, queryKey: key);
    notifyObservers(scope: key);
    _notifyInspectionListeners();

    if (triggerFetch) {
      for (final observer in cacheMap.observers) {
        if (observer.enabled && !observer.isDisposed) {
          observer.fetch();
        }
      }
    }
  }

  /// Triggers a refetch on the first active, enabled observer for [queryKey].
  ///
  /// Returns `true` if a refetch was triggered, or `false` if no active enabled
  /// observer is attached to [queryKey].
  bool refetchQuery(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return false;
    if (_activeSimulations.containsKey(queryKey)) {
      _restoreSimulation(queryKey, cacheMap);
    }
    final refreshedMap = _queriesCacheMap[queryKey];
    if (refreshedMap == null) return false;
    for (final observer in refreshedMap.observers) {
      if (!observer.isDisposed && observer.enabled) {
        observer.refetch();
        return true;
      }
    }
    return false;
  }

  /// Marks the exact cached query identified by [queryKey] as invalidated.
  void invalidateQuery(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    dispatch(cacheMap.query.key, DispatchAction.invalidate, null);
  }

  /// Resets the exact query identified by [queryKey] to its initial loading
  /// state, immediately refetching if active enabled observers are subscribed.
  void resetQuery(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    _resetActiveEntry(cacheMap, triggerFetch: cacheMap.observers.isNotEmpty);
  }

  /// Removes the exact query identified by [queryKey] when inactive, or resets
  /// and refetches it when active observers remain subscribed.
  void removeQuery(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return;
    if (cacheMap.observers.isNotEmpty) {
      _resetActiveEntry(cacheMap, triggerFetch: true);
    } else {
      _remove(cacheMap.query);
    }
  }

  /// Enables or disables all active observers for [queryKey] from DevTools.
  ///
  /// Returns `true` if at least one observer is attached to [queryKey], or
  /// `false` when the query is missing or inactive.
  bool setQueryEnabled(QueryKey queryKey, bool enabled) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null || cacheMap.observers.isEmpty) return false;

    _enabledOverrides[queryKey] = enabled;
    for (final observer in List<Observer>.of(cacheMap.observers)) {
      if (!observer.isDisposed) {
        observer.setEnabled(enabled);
      }
    }
    _recordEvent(
      enabled
          ? QueryCacheEventType.queryEnabled
          : QueryCacheEventType.queryDisabled,
      queryKey: queryKey,
      summary: enabled ? 'Enabled via DevTools' : 'Disabled via DevTools',
    );
    _notifyInspectionListeners();
    return true;
  }

  /// Toggles the enabled state of active observers for [queryKey].
  ///
  /// Disables the query when at least one observer is enabled, or enables all
  /// active observers when all are disabled. Returns `false` when no active
  /// observers are attached to [queryKey].
  bool toggleQueryEnabled(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null || cacheMap.observers.isEmpty) return false;
    final hasEnabled = cacheMap.observers
        .any((observer) => !observer.isDisposed && observer.enabled);
    return setQueryEnabled(queryKey, !hasEnabled);
  }

  /// Toggles a simulated loading state on [queryKey] for DevTools previews.
  ///
  /// When turned off, restores the snapshot that existed prior to simulation.
  bool toggleSimulateLoading(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return false;

    if (_activeSimulations[queryKey] == _SimulationKind.loading) {
      return _restoreSimulation(queryKey, cacheMap);
    }

    _simulatedBackups.putIfAbsent(queryKey, () => cacheMap.query);
    _activeSimulations[queryKey] = _SimulationKind.loading;
    final simulated = cacheMap.query.copyWith(
      status: QueryStatus.loading,
      isFetching: true,
      data: null,
      dataUpdatedAt: null,
      error: null,
      errorUpdatedAt: null,
      isInvalidated: false,
      isRefetchError: false,
    );
    _queriesCacheMap[queryKey] = cacheMap.copyWith(query: simulated);
    _recordEvent(
      QueryCacheEventType.simulationStarted,
      queryKey: queryKey,
      summary: 'Simulated loading',
    );
    notifyObservers(scope: queryKey);
    _notifyInspectionListeners();
    return true;
  }

  /// Toggles a simulated error state on [queryKey] for DevTools previews.
  ///
  /// Returns `null` on success, or an explanatory error message if [queryKey]
  /// uses a narrower typed exception subclass incompatible with [Exception].
  String? toggleSimulateError(
    QueryKey queryKey, {
    String message = 'Simulated DevTools error',
  }) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return 'Query is no longer in cache.';

    if (_activeSimulations[queryKey] == _SimulationKind.error) {
      _restoreSimulation(queryKey, cacheMap);
      return null;
    }

    try {
      final simulated = cacheMap.query.copyWith(
        status: QueryStatus.error,
        error: Exception(message),
        errorUpdatedAt: clock.now(),
        isFetching: false,
        isInvalidated: false,
      );
      _simulatedBackups.putIfAbsent(queryKey, () => cacheMap.query);
      _activeSimulations[queryKey] = _SimulationKind.error;
      _queriesCacheMap[queryKey] = cacheMap.copyWith(query: simulated);
      _recordEvent(
        QueryCacheEventType.simulationStarted,
        queryKey: queryKey,
        summary: 'Simulated error: $message',
        isError: true,
      );
      notifyObservers(scope: queryKey);
      _notifyInspectionListeners();
      return null;
    } on TypeError {
      return 'Query error type is stricter than Exception and cannot hold a simulated Exception.';
    }
  }

  bool _restoreSimulation(QueryKey queryKey, CacheMap cacheMap) {
    final backup = _simulatedBackups.remove(queryKey);
    _activeSimulations.remove(queryKey);
    if (backup == null) {
      _notifyInspectionListeners();
      return false;
    }
    _queriesCacheMap[queryKey] = cacheMap.copyWith(query: backup);
    _recordEvent(
      QueryCacheEventType.simulationRestored,
      queryKey: queryKey,
      summary: 'Restored pre-simulation state',
    );
    notifyObservers(scope: queryKey);
    _notifyInspectionListeners();
    return true;
  }

  /// Updates the cached data of [queryKey] directly from DevTools inspection UI.
  ///
  /// Returns `null` on success, or an error description if [data] does not match
  /// the query's reified `TData` type.
  String? updateQueryDataFromInspector(QueryKey queryKey, Object? data) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return 'Query is no longer in cache.';

    try {
      final updated = cacheMap.query.copyWith(
        data: data,
        status: QueryStatus.success,
        dataUpdatedAt: clock.now(),
        error: null,
        isFetching: false,
        isInvalidated: false,
        fetchMeta: null,
        isRefetchError: false,
      );
      _simulatedBackups.remove(queryKey);
      _activeSimulations.remove(queryKey);
      _queriesCacheMap[queryKey] = cacheMap.copyWith(query: updated);
      _recordEvent(
        QueryCacheEventType.queryDataUpdated,
        queryKey: queryKey,
        summary: 'Data edited via DevTools',
      );
      notifyObservers(scope: queryKey);
      _notifyInspectionListeners();
      return null;
    } on TypeError {
      final expectedType = cacheMap.query.data?.runtimeType;
      return expectedType != null
          ? 'Value does not match $expectedType. Provide dataDeserializer on FqueryDevtools for typed models.'
          : 'Value does not match the query data type. Provide dataDeserializer on FqueryDevtools for typed models.';
    }
  }

  /// The number of queries that are currently fetching.
  int get isFetching {
    return queries.entries
        .where((queryMap) => queryMap.value.isFetching)
        .length;
  }
}
