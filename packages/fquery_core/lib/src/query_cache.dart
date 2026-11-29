import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fquery_core/src/cache_map.dart';
import 'package:fquery_core/src/observer.dart';
import 'package:fquery_core/src/query.dart';
import 'package:fquery_core/src/query_cache_entry.dart';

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
  final QueriesCacheMap _queriesCacheMap = {};
  final List<void Function()> _inspectionListeners = [];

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

        return QueryCacheEntry(
          key: entry.key,
          query: cacheMap.query,
          observerCount: observers.length,
          enabledObserverCount: enabledCount,
          staleDuration: shortestStaleDuration,
          cacheDuration: cacheMap.cacheDuration,
          isGcScheduled: cacheMap.gcTimer?.isActive ?? false,
        );
      }),
    );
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
    final removed = _queriesCacheMap.remove(query.key);
    if (removed != null) {
      _notifyInspectionListeners();
    }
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
    try {
      final cacheMap = _queriesCacheMap[queryKey];
      if (cacheMap == null) throw QueryNotFoundException(queryKey);

      query = cacheMap.query as Query<TData, TError>;

      final observerAdded =
          observer != null && !cacheMap.observers.contains(observer);
      final nextCacheDuration = Duration(
        milliseconds: max(
          cacheMap.cacheDuration.inMilliseconds,
          observer?.cacheDuration.inMilliseconds ?? 0,
        ),
      );
      shouldNotifyInspection =
          observerAdded || nextCacheDuration != cacheMap.cacheDuration;

      _queriesCacheMap[queryKey] = cacheMap.copyWith(
        observers: observerAdded
            ? {...cacheMap.observers, observer}
            : cacheMap.observers,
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
    }
    _gcRoutine(queryKey);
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
      final query = _reducer(
        cacheMap.query,
        action,
        data,
      );
      _queriesCacheMap[queryKey] = cacheMap.copyWith(query: query);
      notifyObservers(scope: queryKey);
      _notifyInspectionListeners();
    } on QueryNotFoundException {
      return;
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
        _queriesCacheMap[query.key] = cacheMap.copyWith(
          query: rebuiltQuery,
        );
        notifyObservers(scope: query.key);
        _notifyInspectionListeners();
        for (final observer in cacheMap.observers) {
          if (observer.enabled && !observer.isDisposed) {
            observer.fetch();
          }
        }
      } else {
        _remove(query);
      }
    }
  }

  /// The number of queries that are currently fetching.
  int get isFetching {
    return queries.entries
        .where((queryMap) => queryMap.value.isFetching)
        .length;
  }
}
