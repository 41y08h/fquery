/// Core query, cache, observer, and mutation primitives for fquery.
///
/// This package contains the framework-agnostic asynchronous state management
/// and caching engine used by fquery. It provides query keys, cache management,
/// observers, pagination, and mutations without depending on Flutter or any UI toolkit.
///
/// ## Architecture Overview
///
/// - [QueryCache]: The centralized query store that holds cached data, tracks active observers,
///   manages automatic garbage collection, and coordinates cache invalidation.
/// - [QueryObserver]: Observes and manages the lifecycle of a single query, handling caching,
///   stale-time checks, automatic interval refetching, and error retries.
/// - [InfiniteQueryObserver]: Extends query observation to paginated datasets, supporting
///   forward and backward pagination, page limits, and sequential refetches.
/// - [MutationObserver]: Manages execution of side-effects/mutations, handling lifecycle
///   transitions (`idle` -> `pending` -> `success` / `error`), optimistic updates, and callbacks.
/// - [QueriesObserver]: Observes a dynamic list of queries in parallel, automatically reconciling
///   observers as query options change.
/// - [QueryKey]: Represents deeply comparable, serializable query keys backed by
///   collection equality.
///
/// ## Quickstart Example
///
/// ```dart
/// import 'package:fquery_core/fquery_core.dart';
///
/// void main() async {
///   // 1. Create a query cache
///   final cache = QueryCache(
///     defaultQueryOptions: DefaultQueryOptions(
///       staleDuration: Duration(seconds: 30),
///       cacheDuration: Duration(minutes: 5),
///     ),
///   );
///
///   // 2. Create an observer for a query
///   final observer = QueryObserver<String, Exception>(
///     cache: cache,
///     queryKey: QueryKey(['user', 123]),
///     queryFn: () async => fetchUserName(123),
///   );
///
///   // 3. Subscribe to state updates
///   observer.subscribe(1, () {
///     final query = observer.query;
///     if (query.isLoading) print('Loading user...');
///     if (query.isSuccess) print('User name: ${query.data}');
///     if (query.isError) print('Error: ${query.error}');
///   });
///
///   // 4. Initialize and trigger the initial fetch
///   observer.initialize();
/// }
///
/// Future<String> fetchUserName(int id) async => 'Alice';
/// ```
library;

export 'src/observer.dart';
export 'src/query.dart' hide BaseQueryOptions, DispatchAction;
export 'src/query_cache.dart';
export 'src/query_cache_entry.dart';
export 'src/query_cache_event.dart';
export 'src/queries_observer.dart';
export 'src/mutation.dart';
export 'src/mutation_cache_entry.dart';
export 'src/mutation_observer.dart';
