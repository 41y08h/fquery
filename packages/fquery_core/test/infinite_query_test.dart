import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
  group('Infinite queries', () {
    test('Infinite query fetches next page', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['q1']),
          initialPageParam: 0,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          queryFn: (int page) {
            return page;
          },
        );

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.first, equals(0));

        o1.fetchNextPage();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.last, equals(1));
      });
    });

    test('Infinite query fetches previous page', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['q1']),
          initialPageParam: 0,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          getPreviousPageParam:
              (firstPage, pages, firstPageParam, pageParams) => firstPage - 1,
          queryFn: (int page) {
            return page;
          },
        );

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.first, equals(0));

        o1.fetchPreviousPage();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.first, equals(-1));
      });
    });

    test('Bidirectional query works', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['q1']),
          initialPageParam: 20, // it is arbitrary to start at page 20
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          getPreviousPageParam:
              (firstPage, pages, firstPageParam, pageParams) => firstPage - 1,
          queryFn: (int page) {
            return page;
          },
        );

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.first, equals(20));

        o1.fetchNextPage();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.last, equals(21));

        o1.fetchPreviousPage();
        async.elapse(Duration(milliseconds: 50));

        expect(o1.query.data!.pages.first, equals(19));
      });
    });

    test('Refetch fetches every page sequentially', () {
      fakeAsync((async) {
        var now = clock.now();
        withClock(Clock(() => now), () {
          final cache = QueryCache();

          final o1 = InfiniteQueryObserver<int, Exception, int>(
            cache: cache,
            queryKey: QueryKey(['q1']),
            initialPageParam: 0,
            getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
                lastPage + 1,
            queryFn: (int page) {
              return page;
            },
          );

          o1.initialize();
          async.elapse(Duration(milliseconds: 50));

          expect(o1.query.data!.pages.first, equals(0));

          o1.fetchNextPage();
          async.elapse(Duration(milliseconds: 50));

          expect(o1.query.data!.pages.last, equals(1));

          final initialTimeStamp = o1.query.dataUpdatedAt;

          now = now.add(const Duration(milliseconds: 50));

          o1.refetch();

          async.elapse(Duration(milliseconds: 50));

          expect(o1.query.data!.pages.first, equals(0));
          expect(o1.query.data!.pages.last, equals(1));
          expect(initialTimeStamp?.isBefore(o1.query.dataUpdatedAt!), isTrue);
        });
      });
    });

    test('maxPages trims oldest page on forward fetch', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['max_forward']),
          maxPages: 2,
          initialPageParam: 1,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          queryFn: (int page) => page,
        );

        o1.initialize();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([1]));

        o1.fetchNextPage();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([1, 2]));

        // Fetching 3rd page trims first page (keeps max 2 pages)
        o1.fetchNextPage();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([2, 3]));
        expect(o1.query.data!.pageParams, equals([2, 3]));
      });
    });

    test('maxPages trims newest page on backward fetch', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['max_backward']),
          maxPages: 2,
          initialPageParam: 5,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          getPreviousPageParam:
              (firstPage, pages, firstPageParam, pageParams) => firstPage - 1,
          queryFn: (int page) => page,
        );

        o1.initialize();
        async.flushMicrotasks();

        o1.fetchNextPage();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([5, 6]));

        // Backward fetch prepends 4 and trims 6
        o1.fetchPreviousPage();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([4, 5]));
        expect(o1.query.data!.pageParams, equals([4, 5]));
      });
    });

    test('getNextPageParam returning null prevents fetchNextPage', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['null_next']),
          initialPageParam: 1,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              null, // no next page
          queryFn: (int page) => page,
        );

        o1.initialize();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([1]));

        o1.fetchNextPage();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([1]));
      });
    });

    test('refetch recovers from initial load error using initialPageParam', () {
      fakeAsync((async) {
        final cache = QueryCache();
        var shouldFail = true;

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['initial_error_recovery']),
          retryCount: 0,
          initialPageParam: 10,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          queryFn: (int page) {
            if (shouldFail) throw Exception('initial fetch failed');
            return page;
          },
        );

        o1.initialize();
        async.flushMicrotasks();

        expect(o1.query.isError, isTrue);
        expect(o1.query.data, isNull);

        // Allow query to succeed on refetch
        shouldFail = false;
        o1.refetch();
        async.flushMicrotasks();

        expect(o1.query.isSuccess, isTrue);
        expect(o1.query.data!.pages, equals([10]));
        expect(o1.query.data!.pageParams, equals([10]));
      });
    });

    test('error during subsequent page fetch preserves previously loaded pages', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = InfiniteQueryObserver<int, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['mid_error']),
          retryCount: 0,
          initialPageParam: 1,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPage + 1,
          queryFn: (int page) {
            if (page == 2) throw Exception('page 2 failed');
            return page;
          },
        );

        o1.initialize();
        async.flushMicrotasks();
        expect(o1.query.data!.pages, equals([1]));

        // Fetching page 2 fails
        o1.fetchNextPage();
        async.flushMicrotasks();

        expect(o1.query.isError, isTrue);
        // Previous page 1 data is preserved
        expect(o1.query.data!.pages, equals([1]));
      });
    });

    test('refetch fetches pages sequentially without racing', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final executionLog = <String>[];

        final observer = InfiniteQueryObserver<String, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['pages_sequential']),
          initialPageParam: 0,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPageParam + 1,
          queryFn: (page) async {
            executionLog.add('start_$page');
            await Future.delayed(const Duration(milliseconds: 50));
            executionLog.add('end_$page');
            return 'data_$page';
          },
        );

        observer.initialize();
        async.elapse(const Duration(milliseconds: 50));

        observer.fetchNextPage();
        async.elapse(const Duration(milliseconds: 50));

        expect(observer.query.data!.pages, equals(['data_0', 'data_1']));

        // Clear log before refetch
        executionLog.clear();

        observer.refetch();

        // Page 0 should have started, but page 1 must NOT start yet (sequential execution)
        async.flushMicrotasks();
        expect(executionLog, equals(['start_0']));

        // After page 0 completes, page 1 starts
        async.elapse(const Duration(milliseconds: 50));
        expect(executionLog, equals(['start_0', 'end_0', 'start_1']));

        // After page 1 completes, both are done
        async.elapse(const Duration(milliseconds: 50));
        expect(executionLog, equals(['start_0', 'end_0', 'start_1', 'end_1']));
        expect(observer.query.data!.pages, equals(['data_0', 'data_1']));
      });
    });

    test('refetch halts and does not fetch remaining pages when observer is disposed', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final executionLog = <String>[];

        final observer = InfiniteQueryObserver<String, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['pages_dispose_stop']),
          initialPageParam: 0,
          getNextPageParam: (lastPage, pages, lastPageParam, pageParams) =>
              lastPageParam + 1,
          queryFn: (page) async {
            executionLog.add('start_$page');
            await Future.delayed(const Duration(milliseconds: 50));
            executionLog.add('end_$page');
            return 'data_$page';
          },
        );

        observer.initialize();
        async.elapse(const Duration(milliseconds: 50));

        observer.fetchNextPage();
        async.elapse(const Duration(milliseconds: 50));

        observer.fetchNextPage();
        async.elapse(const Duration(milliseconds: 50));

        expect(observer.query.data!.pages, equals(['data_0', 'data_1', 'data_2']));

        executionLog.clear();

        // Start sequential refetch
        observer.refetch();
        async.flushMicrotasks();
        expect(executionLog, equals(['start_0']));

        // Dispose observer while page 0 is in-flight
        observer.dispose();

        // Advance time to let page 0 delay expire
        async.elapse(const Duration(milliseconds: 100));

        // Page 0 completed its in-flight delay, but Page 1 and page 2 must NEVER have been started
        expect(executionLog, equals(['start_0', 'end_0']));
      });
    });

    test('fetchMeta is preserved on error to allow detecting failed page direction', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final observer = InfiniteQueryObserver<String, Exception, int>(
          cache: cache,
          queryKey: QueryKey(['failed_direction']),
          initialPageParam: 1,
          retryCount: 0,
          getNextPageParam: (lastPage, pages, lastParam, params) => lastParam + 1,
          queryFn: (pageParam) async {
            if (pageParam == 2) {
              throw Exception('page 2 failed');
            }
            return 'data_$pageParam';
          },
        );

        observer.initialize();
        async.flushMicrotasks();
        expect(observer.query.isSuccess, isTrue);

        observer.fetchNextPage();
        async.flushMicrotasks();

        expect(observer.query.isError, isTrue);
        expect(observer.query.fetchMeta?.direction, equals(FetchDirection.forward));
      });
    });

    group('updateOptions - enabled and cancellation', () {
      test('should reflect enabled changes when updateOptions is called', () {
        final queryCache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: Duration.zero,
          ),
        );

        final observer = InfiniteQueryObserver<String, Exception, int>(
          cache: queryCache,
          queryKey: QueryKey(['infinite-test-opt']),
          queryFn: (page) => 'page-$page',
          enabled: true,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        );

        expect(observer.enabled, isTrue);

        observer.updateOptions(InfiniteQueryOptions(
          queryKey: QueryKey(['infinite-test-opt']),
          queryFn: (page) => 'page-$page',
          enabled: false,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        ));
        expect(observer.enabled, isFalse);

        observer.updateOptions(InfiniteQueryOptions(
          queryKey: QueryKey(['infinite-test-opt']),
          queryFn: (page) => 'page-$page',
          enabled: true,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        ));
        expect(observer.enabled, isTrue);
        observer.dispose();
      });

      test('should cancel fetch when enabled changes from true to false', () async {
        final queryCache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: Duration.zero,
          ),
        );

        final observer = InfiniteQueryObserver<String, Exception, int>(
          cache: queryCache,
          queryKey: QueryKey(['infinite-test-cancel-opt']),
          queryFn: (page) async {
            await Future.delayed(const Duration(milliseconds: 100));
            return 'page-$page';
          },
          enabled: true,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        );

        observer.updateOptions(InfiniteQueryOptions(
          queryKey: QueryKey(['infinite-test-cancel-opt']),
          queryFn: (page) => 'page-$page',
          enabled: false,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        ));

        await observer.fetch();
        expect(observer.query.isFetching, isFalse);
        observer.dispose();
      });

      test('should update state correctly when enabled changes from false to true', () {
        final queryCache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: Duration.zero,
          ),
        );

        final observer = InfiniteQueryObserver<String, Exception, int>(
          cache: queryCache,
          queryKey: QueryKey(['infinite-test-enable-opt']),
          queryFn: (page) => 'page-$page',
          enabled: false,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        );

        expect(observer.enabled, isFalse);

        observer.updateOptions(InfiniteQueryOptions(
          queryKey: QueryKey(['infinite-test-enable-opt']),
          queryFn: (page) => 'page-$page',
          enabled: true,
          initialPageParam: 1,
          getNextPageParam: (lastPage, allPages, lastPageParam, allPageParams) {
            return lastPageParam + 1;
          },
        ));

        expect(observer.enabled, isTrue);
        observer.dispose();
      });

      test('disposing InfiniteQueryObserver resets isFetching and ignores post-dispose calls',
          () {
        fakeAsync((async) {
          final cache = QueryCache();
          var fetchCount = 0;

          final observer = InfiniteQueryObserver<String, Exception, int>(
            cache: cache,
            queryKey: QueryKey(['infinite-dispose-guard']),
            initialPageParam: 1,
            getNextPageParam: (lastPage, allPages, lastParam, allParams) =>
                lastParam + 1,
            queryFn: (page) async {
              fetchCount++;
              await Future.delayed(const Duration(milliseconds: 50));
              return 'page-$page';
            },
          );

          observer.initialize();
          async.flushMicrotasks();
          expect(observer.query.isFetching, isTrue);
          expect(cache.isFetching, equals(1));

          observer.dispose();
          expect(observer.query.isFetching, isFalse);
          expect(cache.isFetching, equals(0));

          observer.initialize();
          observer.refetch();
          observer.fetchNextPage();
          observer.fetchPreviousPage();
          async.elapse(const Duration(milliseconds: 100));

          expect(fetchCount, equals(1));
        });
      });
    });
  });
}
