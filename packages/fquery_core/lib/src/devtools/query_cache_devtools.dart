part of '../query_cache.dart';

enum _SimulationKind { loading, error }

class _DevtoolsCacheState {
  static const int _maxEvents = 200;
  static const int _maxInactiveMutations = 50;

  final List<void Function()> inspectionListeners = [];
  final List<QueryCacheEvent> events = [];
  final Map<MutationObserver, int> mutationIds = Map.identity();
  final Map<int, MutationCacheEntry> mutations = {};
  final Map<QueryKey, Query> simulatedBackups = {};
  final Map<QueryKey, _SimulationKind> activeSimulations = {};
  final Map<QueryKey, bool> enabledOverrides = {};
  int nextEventId = 1;
  int nextMutationId = 1;

  void notifyListeners() {
    if (inspectionListeners.isEmpty) return;
    for (final listener in List<void Function()>.of(inspectionListeners)) {
      listener();
    }
  }

  void recordEvent(
    QueryCacheEventType type, {
    QueryKey? queryKey,
    String? mutationLabel,
    int? mutationId,
    String? summary,
    bool isError = false,
  }) {
    events.add(
      QueryCacheEvent(
        id: nextEventId++,
        type: type,
        timestamp: clock.now(),
        queryKey: queryKey,
        mutationLabel: mutationLabel,
        mutationId: mutationId,
        summary: summary,
        isError: isError,
      ),
    );
    if (events.length > _maxEvents) {
      events.removeAt(0);
    }
  }

  void clearSimulations(QueryKey queryKey) {
    simulatedBackups.remove(queryKey);
    activeSimulations.remove(queryKey);
  }

  void onRemove(QueryKey queryKey, {required bool removed}) {
    clearSimulations(queryKey);
    enabledOverrides.remove(queryKey);
    if (removed) {
      recordEvent(
        QueryCacheEventType.queryRemoved,
        queryKey: queryKey,
      );
      notifyListeners();
    }
  }

  void onBuild(
    QueryKey queryKey, {
    required bool createdNewEntry,
    required bool observerAdded,
    required bool hasObserver,
    required int observerCount,
    required bool shouldNotify,
  }) {
    if (createdNewEntry) {
      recordEvent(
        QueryCacheEventType.queryCreated,
        queryKey: queryKey,
        summary: hasObserver ? 'observers: 1' : null,
      );
    } else if (observerAdded) {
      recordEvent(
        QueryCacheEventType.observerAdded,
        queryKey: queryKey,
        summary: 'observers: $observerCount',
      );
    }
    if (shouldNotify) {
      notifyListeners();
    }
  }

  void onDismantle(
    QueryKey queryKey, {
    required bool removed,
    required int observerCount,
  }) {
    if (!removed) return;
    recordEvent(
      QueryCacheEventType.observerRemoved,
      queryKey: queryKey,
      summary: 'observers: $observerCount',
    );
    notifyListeners();
  }

  void onDispatch(
    QueryKey queryKey,
    DispatchAction action,
    Object? data,
  ) {
    switch (action) {
      case DispatchAction.fetch:
        recordEvent(QueryCacheEventType.fetchStarted, queryKey: queryKey);
      case DispatchAction.success:
      case DispatchAction.refetchSequence:
        recordEvent(QueryCacheEventType.fetchSuccess, queryKey: queryKey);
      case DispatchAction.error:
      case DispatchAction.refetchError:
        recordEvent(
          QueryCacheEventType.fetchError,
          queryKey: queryKey,
          summary: data?.toString(),
          isError: true,
        );
      case DispatchAction.cancelFetch:
        recordEvent(QueryCacheEventType.fetchCancelled, queryKey: queryKey);
      case DispatchAction.invalidate:
        recordEvent(QueryCacheEventType.queryInvalidated, queryKey: queryKey);
    }
    notifyListeners();
  }

  void onReset(QueryKey queryKey) {
    recordEvent(QueryCacheEventType.queryReset, queryKey: queryKey);
    notifyListeners();
  }

  void pruneInactiveMutations() {
    final inactiveIds =
        mutations.values.where((m) => !m.isActive).map((m) => m.id).toList();
    if (inactiveIds.length <= _maxInactiveMutations) return;
    final removeCount = inactiveIds.length - _maxInactiveMutations;
    for (var i = 0; i < removeCount; i++) {
      mutations.remove(inactiveIds[i]);
    }
  }
}

/// DevTools inspection, event timeline, and state-override APIs for [QueryCache].
extension QueryCacheDevtools on QueryCache {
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

        final simulation = _devtools.activeSimulations[entry.key];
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
      List<QueryCacheEvent>.unmodifiable(_devtools.events.reversed);

  /// Snapshots of active and recent mutations tracked by this cache, newest first.
  List<MutationCacheEntry> get mutations => List<MutationCacheEntry>.unmodifiable(
        _devtools.mutations.values.toList().reversed,
      );

  /// Clears all recorded inspection timeline [events].
  void clearEvents() {
    _devtools.events.clear();
    _devtools.notifyListeners();
  }

  /// Clears inactive (disposed) mutation entries from [mutations].
  void clearMutations() {
    _devtools.mutations.removeWhere((_, entry) => !entry.isActive);
    _devtools.notifyListeners();
  }

  /// Registers a [listener] invoked when cache entries, observers, or states change.
  void addInspectionListener(void Function() listener) {
    if (!_devtools.inspectionListeners.contains(listener)) {
      _devtools.inspectionListeners.add(listener);
    }
  }

  /// Unregisters a previously registered inspection [listener].
  void removeInspectionListener(void Function() listener) {
    _devtools.inspectionListeners.remove(listener);
  }

  /// Triggers a refetch on the first active, enabled observer for [queryKey].
  ///
  /// Returns `true` if a refetch was triggered, or `false` if no active enabled
  /// observer is attached to [queryKey].
  bool refetchQuery(QueryKey queryKey) {
    final cacheMap = _queriesCacheMap[queryKey];
    if (cacheMap == null) return false;
    if (_devtools.activeSimulations.containsKey(queryKey)) {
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

    _devtools.enabledOverrides[queryKey] = enabled;
    for (final observer in List<Observer>.of(cacheMap.observers)) {
      if (!observer.isDisposed) {
        observer.setEnabledFromDevtools(enabled);
      }
    }
    _devtools.recordEvent(
      enabled
          ? QueryCacheEventType.queryEnabled
          : QueryCacheEventType.queryDisabled,
      queryKey: queryKey,
      summary: enabled ? 'Enabled via DevTools' : 'Disabled via DevTools',
    );
    _devtools.notifyListeners();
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

    if (_devtools.activeSimulations[queryKey] == _SimulationKind.loading) {
      return _restoreSimulation(queryKey, cacheMap);
    }

    _devtools.simulatedBackups.putIfAbsent(queryKey, () => cacheMap.query);
    _devtools.activeSimulations[queryKey] = _SimulationKind.loading;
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
    _devtools.recordEvent(
      QueryCacheEventType.simulationStarted,
      queryKey: queryKey,
      summary: 'Simulated loading',
    );
    notifyObservers(scope: queryKey);
    _devtools.notifyListeners();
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

    if (_devtools.activeSimulations[queryKey] == _SimulationKind.error) {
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
      _devtools.simulatedBackups.putIfAbsent(queryKey, () => cacheMap.query);
      _devtools.activeSimulations[queryKey] = _SimulationKind.error;
      _queriesCacheMap[queryKey] = cacheMap.copyWith(query: simulated);
      _devtools.recordEvent(
        QueryCacheEventType.simulationStarted,
        queryKey: queryKey,
        summary: 'Simulated error: $message',
        isError: true,
      );
      notifyObservers(scope: queryKey);
      _devtools.notifyListeners();
      return null;
    } on TypeError {
      return 'Query error type is stricter than Exception and cannot hold a simulated Exception.';
    }
  }

  bool _restoreSimulation(QueryKey queryKey, CacheMap cacheMap) {
    final backup = _devtools.simulatedBackups.remove(queryKey);
    _devtools.activeSimulations.remove(queryKey);
    if (backup == null) {
      _devtools.notifyListeners();
      return false;
    }
    _queriesCacheMap[queryKey] = cacheMap.copyWith(query: backup);
    _devtools.recordEvent(
      QueryCacheEventType.simulationRestored,
      queryKey: queryKey,
      summary: 'Restored pre-simulation state',
    );
    notifyObservers(scope: queryKey);
    _devtools.notifyListeners();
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
      _devtools.clearSimulations(queryKey);
      _queriesCacheMap[queryKey] = cacheMap.copyWith(query: updated);
      _devtools.recordEvent(
        QueryCacheEventType.queryDataUpdated,
        queryKey: queryKey,
        summary: 'Data edited via DevTools',
      );
      notifyObservers(scope: queryKey);
      _devtools.notifyListeners();
      return null;
    } on TypeError {
      final expectedType = cacheMap.query.data?.runtimeType;
      return expectedType != null
          ? 'Value does not match $expectedType. Provide dataDeserializer on FqueryDevtools for typed models.'
          : 'Value does not match the query data type. Provide dataDeserializer on FqueryDevtools for typed models.';
    }
  }
}

/// Internal DevTools hooks used by observers inside `fquery_core`.
extension QueryCacheDevtoolsInternal on QueryCache {
  /// Returns an active DevTools `enabled` override for [queryKey], if any.
  bool? enabledOverrideFor(QueryKey queryKey) =>
      _devtools.enabledOverrides[queryKey];

  /// Clears any DevTools `enabled` override for [queryKey].
  void clearEnabledOverride(QueryKey queryKey) {
    _devtools.enabledOverrides.remove(queryKey);
  }

  /// Records a mutation state transition dispatched by [observer].
  void recordMutationDispatch(
    MutationObserver observer,
    MutationDispatchAction action,
  ) {
    if (action == MutationDispatchAction.reset &&
        !_devtools.mutationIds.containsKey(observer)) {
      return;
    }

    final id = _devtools.mutationIds[observer] ??
        _devtools.mutationIds.putIfAbsent(
          observer,
          () => _devtools.nextMutationId++,
        );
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
    _devtools.mutations[id] = entry;

    switch (action) {
      case MutationDispatchAction.mutate:
        _devtools.recordEvent(
          QueryCacheEventType.mutationStarted,
          mutationId: id,
          mutationLabel: entry.displayLabel,
          summary: observer.vars != null ? 'variables: ${observer.vars}' : null,
        );
      case MutationDispatchAction.success:
        _devtools.recordEvent(
          QueryCacheEventType.mutationSuccess,
          mutationId: id,
          mutationLabel: entry.displayLabel,
        );
      case MutationDispatchAction.error:
        _devtools.recordEvent(
          QueryCacheEventType.mutationError,
          mutationId: id,
          mutationLabel: entry.displayLabel,
          summary: observer.mutation.error?.toString(),
          isError: true,
        );
      case MutationDispatchAction.reset:
        _devtools.recordEvent(
          QueryCacheEventType.mutationReset,
          mutationId: id,
          mutationLabel: entry.displayLabel,
        );
    }

    _devtools.notifyListeners();
  }

  /// Marks a tracked [MutationObserver] as inactive upon disposal.
  void detachMutationObserver(MutationObserver observer) {
    final id = _devtools.mutationIds.remove(observer);
    if (id == null) return;
    final existing = _devtools.mutations[id];
    if (existing == null) return;
    _devtools.mutations[id] = MutationCacheEntry(
      id: existing.id,
      label: existing.label,
      status: existing.status,
      variables: existing.variables,
      data: existing.data,
      error: existing.error,
      submittedAt: existing.submittedAt,
      isActive: false,
    );
    _devtools.pruneInactiveMutations();
    _devtools.notifyListeners();
  }
}
