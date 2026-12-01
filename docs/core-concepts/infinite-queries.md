---
description: "Build bidirectional pagination and infinite scroll in Flutter with InfiniteQueryObserver, next/previous page params, and maxPages capping."
---

# Infinite Queries

`InfiniteQueryObserver` manages paginated data where pages are fetched sequentially, either forward (e.g. infinite scrolling) or backward (e.g. chat message histories).

Data is encapsulated in an `InfiniteQueryData<TData, TPageParam>`, which stores:
- `pages`: A `List<TData>` containing each loaded page.
- `pageParams`: A `List<TPageParam>` containing the parameter used for each page.

## Try It Live

Test bidirectional forward/backward pagination from Page 5, watch `maxPages: 3` drop older pages, and run sequential refetches in the live Flutter app:

<FlutterLiveDemo
  demo="infinite"
  title="Bidirectional Infinite Query (maxPages: 3)"
  subtitle="Load Page 4 backward or Page 6/7 forward and inspect loaded pages in memory."
  badge="Live App + Runnable Code"
>
<template #builder>

<<< @/runnable_examples/lib/infinite_builder.dart

</template>
<template #hook>

<<< @/runnable_examples/lib/infinite_hooks.dart

</template>
</FlutterLiveDemo>

## Setup Example

```dart
final observer = InfiniteQueryObserver<PageResult, Exception, int>(
  cache: cache,
  queryKey: QueryKey(['feed']),
  initialPageParam: 1,
  queryFn: (page) => api.fetchFeedPage(page),
  getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
    return lastPage.hasMore ? lastPageParam + 1 : null;
  },
  getPreviousPageParam: (firstPage, allPages, firstPageParam, allPageParams) {
    return firstPageParam > 1 ? firstPageParam - 1 : null;
  },
  maxPages: 10, // Retains at most 10 pages in memory
);

observer.initialize();
```

## Pagination Actions

### Fetching Next Page
```dart
observer.fetchNextPage();
```

### Fetching Previous Page
```dart
observer.fetchPreviousPage();
```

## Sequential Refetching

When an infinite query is refetched (or invalidated), `InfiniteQueryObserver` refetches **all existing cached pages sequentially**, preserving the exact page count and updating cached entries in-place.

If any page fetch fails during the sequence, the refetch stops, preserving previously resolved pages and safely reporting the error without data corruption.

## Detecting Refetch Errors

Because an infinite query can fail during an initial load, a forward/backward page fetch, or a background sequential refetch, you can check **`isRefetchError`** to tell specifically when a sequential refetch failed after data was already loaded:

- **On `InfiniteQueryObserver` (`fquery_core`)**: inspect `observer.query.isRefetchError` (alongside `observer.query.error` and `observer.query.data`).
- **On `InfiniteQueryResult` (`InfiniteQueryBuilder` / `useInfiniteQuery`)**: inspect `result.isRefetchError` to distinguish a refetch failure from `result.isFetchNextPageError`, `result.isFetchPreviousPageError`, or an initial load error (`result.isError && result.data == null`).

When a sequential refetch fails:
- `isRefetchError` is `true`
- `isError` (and `status == QueryStatus.error`) is also `true`
- `error` holds the failure from the page that failed
- `data` still retains the previously cached (and any already-refetched) pages so your UI does not have to blank out

```dart
if (query.isRefetchError) {
  // Sequential refetch failed, but cached pages (`query.data`) are still available
  showSnackBar('Failed to refresh feed: ${query.error}');
} else if (query.isFetchNextPageError) {
  // `fetchNextPage()` failed
} else if (query.isFetchPreviousPageError) {
  // `fetchPreviousPage()` failed
} else if (query.isError) {
  // Initial fetch failed with no cached pages yet
}
```

`isRefetchError` resets back to `false` once a subsequent fetch or refetch completes successfully.
