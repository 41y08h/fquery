import 'package:flutter/widgets.dart';
import 'package:fquery_core/devtools.dart';
import 'package:fquery_core/fquery_core.dart';

/// Custom serializer callback used by [FqueryDevtools] to convert arbitrary
/// Dart model objects into inspectable JSON-like values (`Map`, `List`, or
/// primitives) inside the data explorer.
typedef FqueryDataSerializer = Object? Function(Object? value);

/// Custom deserializer callback used by [FqueryDevtools] when saving edited JSON
/// back into a typed query cache entry.
typedef FqueryDataDeserializer = Object? Function(QueryKey key, Object? json);

/// Top-level inspector tabs shown inside [FqueryDevtools].
enum DevtoolsTab {
  /// Cached queries, live status badges, actions, and data/error explorer.
  queries,

  /// Active and recent mutations with variables, results, and errors.
  mutations,

  /// Chronological cache and mutation lifecycle timeline.
  timeline,
}

/// Screen corner where the floating [FqueryDevtools] toggle button docks.
enum FqueryDevtoolsPosition {
  /// Bottom-right corner.
  bottomRight,

  /// Bottom-left corner.
  bottomLeft,

  /// Top-right corner.
  topRight,

  /// Top-left corner.
  topLeft,
}

/// Visual lifecycle classification shown for a query inside DevTools.
enum DevtoolsQueryStatus {
  /// A network/async request is currently in flight (`query.isFetching`).
  fetching,

  /// Cached data is present, observed, and still within its stale duration.
  fresh,

  /// Cached data is present and observed, but stale or invalidated.
  stale,

  /// No active observers are currently attached (`observerCount == 0`).
  inactive,

  /// Active query currently in error state (`query.isError`).
  error,

  /// Active initial query with no fetch in flight (for example, `enabled: false`).
  paused,
}

/// Filter tabs displayed in the DevTools query list header.
enum DevtoolsQueryFilter {
  /// Shows all queries currently in the cache.
  all,

  /// Shows queries with an in-flight fetch.
  fetching,

  /// Shows active queries whose data is fresh.
  fresh,

  /// Shows active queries whose data is stale or invalidated.
  stale,

  /// Shows queries with zero active observers.
  inactive,

  /// Shows queries with a current error or refetch error.
  error,
}

/// Extension helpers for [DevtoolsQueryStatus] labels.
extension DevtoolsQueryStatusInfo on DevtoolsQueryStatus {
  /// Human-readable short badge label.
  String get label {
    switch (this) {
      case DevtoolsQueryStatus.fetching:
        return 'Fetching';
      case DevtoolsQueryStatus.fresh:
        return 'Fresh';
      case DevtoolsQueryStatus.stale:
        return 'Stale';
      case DevtoolsQueryStatus.inactive:
        return 'Inactive';
      case DevtoolsQueryStatus.error:
        return 'Error';
      case DevtoolsQueryStatus.paused:
        return 'Paused';
    }
  }
}

/// Extension helpers for [DevtoolsQueryFilter] labels.
extension DevtoolsQueryFilterInfo on DevtoolsQueryFilter {
  /// Human-readable filter chip label.
  String get label {
    switch (this) {
      case DevtoolsQueryFilter.all:
        return 'All';
      case DevtoolsQueryFilter.fetching:
        return 'Fetching';
      case DevtoolsQueryFilter.fresh:
        return 'Fresh';
      case DevtoolsQueryFilter.stale:
        return 'Stale';
      case DevtoolsQueryFilter.inactive:
        return 'Inactive';
      case DevtoolsQueryFilter.error:
        return 'Error';
    }
  }
}

/// Computes the primary [DevtoolsQueryStatus] badge for [entry] at [now].
DevtoolsQueryStatus classifyEntry(QueryCacheEntry entry, DateTime now) {
  final query = entry.query;
  if (query.isFetching) return DevtoolsQueryStatus.fetching;
  if (!entry.isActive) return DevtoolsQueryStatus.inactive;
  if (query.isError) return DevtoolsQueryStatus.error;
  if (query.isLoading) return DevtoolsQueryStatus.paused;
  return entry.isStale(now)
      ? DevtoolsQueryStatus.stale
      : DevtoolsQueryStatus.fresh;
}

/// Returns whether [entry] matches [filter] at [now].
bool matchesFilter(
  QueryCacheEntry entry,
  DevtoolsQueryFilter filter,
  DateTime now,
) {
  final query = entry.query;
  switch (filter) {
    case DevtoolsQueryFilter.all:
      return true;
    case DevtoolsQueryFilter.fetching:
      return query.isFetching;
    case DevtoolsQueryFilter.fresh:
      return !query.isFetching &&
          entry.isActive &&
          query.isSuccess &&
          !entry.isStale(now);
    case DevtoolsQueryFilter.stale:
      return !query.isFetching &&
          entry.isActive &&
          query.isSuccess &&
          entry.isStale(now);
    case DevtoolsQueryFilter.inactive:
      return !entry.isActive;
    case DevtoolsQueryFilter.error:
      return query.isError || query.isRefetchError;
  }
}

/// Color theme used by the [FqueryDevtools] overlay and inspector panel.
class FqueryDevtoolsTheme {
  /// Main panel background color.
  final Color background;

  /// Card and secondary container background color.
  final Color surface;

  /// Highlighted or selected row background color.
  final Color surfaceElevated;

  /// Divider and hairline border color.
  final Color border;

  /// Primary text and icon color.
  final Color textPrimary;

  /// Muted secondary label color.
  final Color textSecondary;

  /// Brand accent color.
  final Color accent;

  /// Color used for [DevtoolsQueryStatus.fetching].
  final Color fetchingColor;

  /// Color used for [DevtoolsQueryStatus.fresh].
  final Color freshColor;

  /// Color used for [DevtoolsQueryStatus.stale].
  final Color staleColor;

  /// Color used for [DevtoolsQueryStatus.inactive].
  final Color inactiveColor;

  /// Color used for [DevtoolsQueryStatus.error].
  final Color errorColor;

  /// Color used for [DevtoolsQueryStatus.paused].
  final Color pausedColor;

  /// Tree explorer key text color.
  final Color jsonKeyColor;

  /// Tree explorer string value color.
  final Color jsonStringColor;

  /// Tree explorer numeric value color.
  final Color jsonNumberColor;

  /// Tree explorer boolean value color.
  final Color jsonBooleanColor;

  /// Tree explorer null value color.
  final Color jsonNullColor;

  /// Creates a custom [FqueryDevtoolsTheme].
  const FqueryDevtoolsTheme({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.fetchingColor,
    required this.freshColor,
    required this.staleColor,
    required this.inactiveColor,
    required this.errorColor,
    required this.pausedColor,
    required this.jsonKeyColor,
    required this.jsonStringColor,
    required this.jsonNumberColor,
    required this.jsonBooleanColor,
    required this.jsonNullColor,
  });

  /// Default dark slate theme inspired by TanStack Query DevTools.
  const FqueryDevtoolsTheme.dark()
      : background = const Color(0xFF0F172A),
        surface = const Color(0xFF1E293B),
        surfaceElevated = const Color(0xFF283548),
        border = const Color(0xFF334155),
        textPrimary = const Color(0xFFF8FAFC),
        textSecondary = const Color(0xFF94A3B8),
        accent = const Color(0xFF38BDF8),
        fetchingColor = const Color(0xFF3B82F6),
        freshColor = const Color(0xFF22C55E),
        staleColor = const Color(0xFFF59E0B),
        inactiveColor = const Color(0xFF64748B),
        errorColor = const Color(0xFFEF4444),
        pausedColor = const Color(0xFFA855F7),
        jsonKeyColor = const Color(0xFF7DD3FC),
        jsonStringColor = const Color(0xFF86EFAC),
        jsonNumberColor = const Color(0xFFFCD34D),
        jsonBooleanColor = const Color(0xFFC4B5FD),
        jsonNullColor = const Color(0xFF94A3B8);

  /// Clean light theme for bright app backgrounds.
  const FqueryDevtoolsTheme.light()
      : background = const Color(0xFFF8FAFC),
        surface = const Color(0xFFFFFFFF),
        surfaceElevated = const Color(0xFFE2E8F0),
        border = const Color(0xFFCBD5E1),
        textPrimary = const Color(0xFF0F172A),
        textSecondary = const Color(0xFF475569),
        accent = const Color(0xFF0284C7),
        fetchingColor = const Color(0xFF2563EB),
        freshColor = const Color(0xFF16A34A),
        staleColor = const Color(0xFFD97706),
        inactiveColor = const Color(0xFF64748B),
        errorColor = const Color(0xFFDC2626),
        pausedColor = const Color(0xFF9333EA),
        jsonKeyColor = const Color(0xFF0369A1),
        jsonStringColor = const Color(0xFF15803D),
        jsonNumberColor = const Color(0xFFB45309),
        jsonBooleanColor = const Color(0xFF7E22CE),
        jsonNullColor = const Color(0xFF64748B);

  /// Returns the status accent color corresponding to [status].
  Color colorForStatus(DevtoolsQueryStatus status) {
    switch (status) {
      case DevtoolsQueryStatus.fetching:
        return fetchingColor;
      case DevtoolsQueryStatus.fresh:
        return freshColor;
      case DevtoolsQueryStatus.stale:
        return staleColor;
      case DevtoolsQueryStatus.inactive:
        return inactiveColor;
      case DevtoolsQueryStatus.error:
        return errorColor;
      case DevtoolsQueryStatus.paused:
        return pausedColor;
    }
  }

  /// Returns the accent color corresponding to a [filter] chip.
  Color colorForFilter(DevtoolsQueryFilter filter) {
    switch (filter) {
      case DevtoolsQueryFilter.all:
        return accent;
      case DevtoolsQueryFilter.fetching:
        return fetchingColor;
      case DevtoolsQueryFilter.fresh:
        return freshColor;
      case DevtoolsQueryFilter.stale:
        return staleColor;
      case DevtoolsQueryFilter.inactive:
        return inactiveColor;
      case DevtoolsQueryFilter.error:
        return errorColor;
    }
  }

  /// Returns the accent color corresponding to a [MutationStatus].
  Color colorForMutationStatus(MutationStatus status) {
    switch (status) {
      case MutationStatus.idle:
        return inactiveColor;
      case MutationStatus.pending:
        return fetchingColor;
      case MutationStatus.success:
        return freshColor;
      case MutationStatus.error:
        return errorColor;
    }
  }

  /// Returns the accent color corresponding to a [QueryCacheEventType].
  Color colorForEventType(QueryCacheEventType type) {
    switch (type) {
      case QueryCacheEventType.fetchStarted:
      case QueryCacheEventType.mutationStarted:
        return fetchingColor;
      case QueryCacheEventType.fetchSuccess:
      case QueryCacheEventType.mutationSuccess:
      case QueryCacheEventType.queryDataUpdated:
      case QueryCacheEventType.queryEnabled:
      case QueryCacheEventType.simulationRestored:
        return freshColor;
      case QueryCacheEventType.fetchError:
      case QueryCacheEventType.mutationError:
        return errorColor;
      case QueryCacheEventType.queryInvalidated:
      case QueryCacheEventType.queryReset:
      case QueryCacheEventType.simulationStarted:
        return staleColor;
      case QueryCacheEventType.observerAdded:
      case QueryCacheEventType.queryCreated:
        return accent;
      case QueryCacheEventType.observerRemoved:
      case QueryCacheEventType.fetchCancelled:
      case QueryCacheEventType.queryRemoved:
      case QueryCacheEventType.mutationReset:
        return inactiveColor;
      case QueryCacheEventType.queryDisabled:
        return pausedColor;
    }
  }
}

/// Extension helpers for [MutationStatus] display labels.
extension DevtoolsMutationStatusInfo on MutationStatus {
  /// Human-readable label for a mutation status pill.
  String get label {
    switch (this) {
      case MutationStatus.idle:
        return 'Idle';
      case MutationStatus.pending:
        return 'Pending';
      case MutationStatus.success:
        return 'Success';
      case MutationStatus.error:
        return 'Error';
    }
  }
}

/// Extension helpers for [QueryCacheEventType] timeline labels.
extension DevtoolsEventTypeInfo on QueryCacheEventType {
  /// Concise label shown inside timeline event pills.
  String get label {
    switch (this) {
      case QueryCacheEventType.queryCreated:
        return 'Created';
      case QueryCacheEventType.observerAdded:
        return 'Observer +';
      case QueryCacheEventType.observerRemoved:
        return 'Observer -';
      case QueryCacheEventType.fetchStarted:
        return 'Fetch';
      case QueryCacheEventType.fetchSuccess:
        return 'Success';
      case QueryCacheEventType.fetchError:
        return 'Error';
      case QueryCacheEventType.fetchCancelled:
        return 'Cancelled';
      case QueryCacheEventType.queryInvalidated:
        return 'Invalidated';
      case QueryCacheEventType.queryReset:
        return 'Reset';
      case QueryCacheEventType.queryRemoved:
        return 'Removed';
      case QueryCacheEventType.queryEnabled:
        return 'Enabled';
      case QueryCacheEventType.queryDisabled:
        return 'Disabled';
      case QueryCacheEventType.queryDataUpdated:
        return 'Edited';
      case QueryCacheEventType.simulationStarted:
        return 'Simulated';
      case QueryCacheEventType.simulationRestored:
        return 'Restored';
      case QueryCacheEventType.mutationStarted:
        return 'Mutate';
      case QueryCacheEventType.mutationSuccess:
        return 'Mutated';
      case QueryCacheEventType.mutationError:
        return 'Mut Error';
      case QueryCacheEventType.mutationReset:
        return 'Mut Reset';
    }
  }
}
