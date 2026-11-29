import 'package:flutter/widgets.dart';
import 'package:fquery/src/widgets/cache_provider.dart';
import 'package:fquery/src/widgets/safe_set_state.dart';
import 'package:fquery_core/fquery_core.dart';

/// Builder widget for infinite queries
class InfiniteQueryBuilder<TData, TError extends Exception, TPageParam>
    extends StatefulWidget {
  /// The builder function which recevies the [InfiniteQueryResult] along with the [BuildContext]
  final Widget Function(
      BuildContext, InfiniteQueryResult<TData, TError, TPageParam>) builder;

  final InfiniteQueryOptions<TData, TError, TPageParam> options;

  /// Creates a new [InfiniteQueryBuilder] instance.
  const InfiniteQueryBuilder(this.options, {required this.builder});

  @override
  State<InfiniteQueryBuilder<TData, TError, TPageParam>> createState() =>
      _InfiniteQueryBuilderState<TData, TError, TPageParam>();
}

class _InfiniteQueryBuilderState<TData, TError extends Exception, TPageParam>
    extends State<InfiniteQueryBuilder<TData, TError, TPageParam>>
    with SafeSetStateMixin {
  late final QueryCache cache;
  late final InfiniteQueryObserver<TData, TError, TPageParam> observer;
  bool initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (initialized) return;
    initialized = true;

    cache = CacheProvider.get(context);
    observer = InfiniteQueryObserver(
      cache: cache,
      queryFn: widget.options.queryFn,
      queryKey: widget.options.queryKey,
      cacheDuration: widget.options.cacheDuration,
      enabled: widget.options.enabled,
      refetchInterval: widget.options.refetchInterval,
      refetchOnMount: widget.options.refetchOnMount,
      retryCount: widget.options.retryCount,
      retryDelay: widget.options.retryDelay,
      staleDuration: widget.options.staleDuration,
      getNextPageParam: widget.options.getNextPageParam,
      initialPageParam: widget.options.initialPageParam,
      getPreviousPageParam: widget.options.getPreviousPageParam,
      maxPages: widget.options.maxPages,
    )
      ..subscribe(hashCode, () => safeSetState())
      ..initialize();
  }

  @override
  void didUpdateWidget(
      covariant InfiniteQueryBuilder<TData, TError, TPageParam> oldWidget) {
    super.didUpdateWidget(oldWidget);
    observer.updateOptions(widget.options);
  }

  @override
  void dispose() {
    observer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isFetchingNextPage = observer.query.isFetching &&
        observer.query.fetchMeta?.direction == FetchDirection.forward;
    final isFetchingPreviousPage = observer.query.isFetching &&
        observer.query.fetchMeta?.direction == FetchDirection.backward;

    final isFetchNextPageError = observer.query.isError &&
        observer.query.fetchMeta?.direction == FetchDirection.forward;
    final isFetchPreviousPageError = observer.query.isError &&
        observer.query.fetchMeta?.direction == FetchDirection.backward;

    late final bool hasNextPage;
    late final bool hasPreviousPage;
    final data = observer.query.data;

    if (data == null) {
      hasNextPage = false;
      hasPreviousPage = false;
    } else {
      final pages = data.pages;
      final firstPage = pages.first;
      final lastPage = pages.last;
      final pageParams = data.pageParams;
      final firstPageParam = pageParams.first;
      final lastPageParam = pageParams.last;

      final nextPageParam = widget.options.getNextPageParam(
        lastPage,
        pages,
        lastPageParam,
        pageParams,
      );

      final previousPageParam = widget.options.getPreviousPageParam?.call(
        firstPage,
        pages,
        firstPageParam,
        pageParams,
      );

      hasNextPage = nextPageParam != null;
      hasPreviousPage = previousPageParam != null;
    }

    final infiniteQuery = InfiniteQueryResult<TData, TError, TPageParam>(
      fetchNextPage: observer.fetchNextPage,
      fetchPreviousPage: observer.fetchPreviousPage,
      isFetchingNextPage: isFetchingNextPage,
      isFetchingPreviousPage: isFetchingPreviousPage,
      hasNextPage: hasNextPage,
      hasPreviousPage: hasPreviousPage,
      isRefetching: observer.query.isFetching &&
          !isFetchingNextPage &&
          !isFetchingPreviousPage,
      data: observer.query.data,
      dataUpdatedAt: observer.query.dataUpdatedAt,
      error: observer.query.error,
      errorUpdatedAt: observer.query.errorUpdatedAt,
      isError: observer.query.isError,
      isLoading: observer.query.isLoading,
      isFetching: observer.query.isFetching,
      isSuccess: observer.query.isSuccess,
      status: observer.query.status,
      refetch: observer.refetch,
      isFetchNextPageError: isFetchNextPageError,
      isFetchPreviousPageError: isFetchPreviousPageError,
      isInvalidated: observer.query.isInvalidated,
      isRefetchError: observer.query.isRefetchError,
    );

    return widget.builder(
      context,
      infiniteQuery,
    );
  }
}
