import 'dart:async';
import 'package:test/test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:clock/clock.dart';

void main() {
  test('GC uses the longest cache duration of the lifetime', () {
    fakeAsync((async) {
      final cache = QueryCache();

      final firstObs = QueryObserver(
        cache: cache,
        queryKey: QueryKey(['gc']),
        queryFn: () {
          return 1;
        },
        cacheDuration: Duration(milliseconds: 10),
      );

      final secondObs = QueryObserver(
        cache: cache,
        queryKey: QueryKey(['gc']),
        queryFn: () {
          return 2;
        },
        cacheDuration: Duration(milliseconds: 30),
      );

      cache.dismantle(secondObs);
      cache.dismantle(firstObs);

      async.elapse(Duration(milliseconds: 20));
      expect(cache.queries, isNotEmpty);

      async.elapse(Duration(milliseconds: 20));
      expect(cache.queries, isEmpty);
    });
  });

  test('Notifications are scoped', () {
    fakeAsync((async) {
      final cache = QueryCache();
      var count = 0;

      final o1 = QueryObserver(
          cache: cache, queryKey: QueryKey(['q1']), queryFn: () => 1);

      final o2 = QueryObserver(
          cache: cache, queryKey: QueryKey(['q2']), queryFn: () => 2);

      o1.subscribe(1, () {
        count++;
      });

      o2.subscribe(1, () {
        count++;
      });

      o1.initialize();
      async.elapse(Duration(milliseconds: 10));

      // 1+1 because of `fetch` and `success` notifications from o1
      expect(count, equals(2));
    });
  });

  group('Query states are sane', () {
    test('Query initial state is sane', () {
      final cache = QueryCache();

      final o1 = QueryObserver(
          cache: cache, queryKey: QueryKey(['q1']), queryFn: () => 1);

      expect(o1.query.isFetching, isFalse);
      expect(o1.query.data, isNull);
      expect(o1.query.error, isNull);
      expect(o1.query.status, equals(QueryStatus.loading));
      expect(o1.query.dataUpdatedAt, isNull);
      expect(o1.query.errorUpdatedAt, isNull);
      expect(o1.query.fetchMeta, isNull);
      expect(o1.query.isInvalidated, isFalse);
      expect(o1.query.isRefetchError, isFalse);
    });

    test('Query fetch state is sane', () {
      final cache = QueryCache();

      final o1 = QueryObserver(
          cache: cache, queryKey: QueryKey(['q1']), queryFn: () => 1);

      o1.initialize();

      expect(o1.query.isFetching, isTrue);
      expect(o1.query.data, isNull);
      expect(o1.query.error, isNull);
      expect(o1.query.status, equals(QueryStatus.loading));
      expect(o1.query.dataUpdatedAt, isNull);
      expect(o1.query.errorUpdatedAt, isNull);
      expect(o1.query.fetchMeta, isNull);
      expect(o1.query.isInvalidated, isFalse);
      expect(o1.query.isRefetchError, isFalse);
    });

    test('Query success state is sane', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            queryFn: () {
              return 1;
            });

        o1.initialize();
        async.flushMicrotasks();

        expect(o1.query.isFetching, isFalse);
        expect(o1.query.data, isNotNull);
        expect(o1.query.error, isNull);
        expect(o1.query.status, equals(QueryStatus.success));
        expect(o1.query.dataUpdatedAt, isNotNull);
        expect(o1.query.errorUpdatedAt, isNull);
        expect(o1.query.fetchMeta, isNull);
        expect(o1.query.isInvalidated, isFalse);
        expect(o1.query.isRefetchError, isFalse);
      });
    });

    test('Query error state is sane', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            retryCount: 0,
            queryFn: () {
              throw Exception('error');
            });

        o1.initialize();

        async.flushMicrotasks();

        expect(o1.query.isFetching, isFalse);
        expect(o1.query.data, isNull);
        expect(o1.query.error, isNotNull);
        expect(o1.query.status, equals(QueryStatus.error));
        expect(o1.query.dataUpdatedAt, isNull);
        expect(o1.query.errorUpdatedAt, isNotNull);
        expect(o1.query.fetchMeta, isNull);
        expect(o1.query.isInvalidated, isFalse);
        expect(o1.query.isRefetchError, isFalse);
      });
    });
  });

  group(
      'Query configuration options are respected and produces effects as expected',
      () {
    test('Retries before giving up', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            retryCount: 3,
            retryDelay: Duration.zero,
            queryFn: () {
              count++;
              throw Exception('error');
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 500));

        expect(count, equals(4));
      });
    });

    test('Retries can be turned off', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            retryCount: 0,
            retryDelay: Duration.zero,
            queryFn: () {
              count++;
              throw Exception('error');
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 500));

        expect(count, equals(1));
      });
    });

    test('Retry delay is respected', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            retryCount: 3,
            retryDelay: Duration(milliseconds: 100),
            queryFn: () {
              count++;
              throw Exception('error');
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(count, equals(1));

        async.elapse(Duration(milliseconds: 100));
        expect(count, equals(2));
      });
    });

    test('Enable/disable side effects work', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            enabled: false,
            queryFn: () {
              count++;
              return 1;
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(count, equals(0));

        o1.updateOptions(
          QueryOptions(
              enabled: true, queryKey: o1.queryKey, queryFn: o1.queryFn),
        );

        async.elapse(Duration(milliseconds: 50));
        expect(count, equals(1));
      });
    });

    test('Refetches in specified intervals', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            refetchInterval: Duration(milliseconds: 20),
            queryFn: () {
              count++;
              return 1;
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(count, greaterThan(1));
      });
    });

    test('Refetch interval changes are respected', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            refetchInterval: Duration(milliseconds: 100),
            queryFn: () {
              count++;
              return 1;
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(count, equals(1));

        o1.updateOptions(
          QueryOptions(
              refetchInterval: Duration(milliseconds: 10),
              queryKey: o1.queryKey,
              queryFn: o1.queryFn),
        );

        async.elapse(Duration(milliseconds: 50));
        expect(count, greaterThan(2));
      });
    });

    test('Query is refetched when invalidated', () {
      fakeAsync((async) {
        final cache = QueryCache();

        var count = 0;
        final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            queryFn: () {
              count++;
              return 1;
            });

        o1.initialize();
        async.elapse(Duration(milliseconds: 50));

        expect(count, equals(1));

        cache.invalidateQueries(['q1']);

        async.elapse(Duration(milliseconds: 50));
        expect(count, equals(2));
      });
    });

    test('Refetch on mount works', () {
      fakeAsync((async) {
        var now = clock.now();

        withClock(Clock(() => now), () {
          final cache = QueryCache();

          var count = 0;
          final o1 = QueryObserver(
            cache: cache,
            queryKey: QueryKey(['q1']),
            refetchOnMount: RefetchOnMount.always,
            queryFn: () {
              count++;
              return 1;
            },
          );

          o1.initialize();

          async.elapse(const Duration(milliseconds: 50));

          o1.initialize();
          async.flushMicrotasks();

          expect(count, equals(2));

          o1.updateOptions(
            QueryOptions(
              refetchOnMount: RefetchOnMount.never,
              queryKey: o1.queryKey,
              queryFn: o1.queryFn,
            ),
          );

          o1.initialize();
          async.flushMicrotasks();
          async.elapse(const Duration(milliseconds: 50));

          expect(count, equals(2));

          o1.updateOptions(
            QueryOptions(
              staleDuration: const Duration(milliseconds: 50),
              refetchOnMount: RefetchOnMount.stale,
              queryKey: o1.queryKey,
              queryFn: o1.queryFn,
            ),
          );

          now = now.add(const Duration(milliseconds: 100));

          o1.initialize();
          async.flushMicrotasks();
          async.elapse(const Duration(milliseconds: 100));

          expect(count, equals(3));
        });
      });
    });
  });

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
  });

  group('Mutations', () {
    test('Mutation transitions from idle to success', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        expect(observer.mutation.isIdle, isTrue);
        expect(observer.mutation.data, isNull);

        observer.mutate(42);
        async.flushMicrotasks();

        expect(observer.mutation.isSuccess, isTrue);
        expect(observer.mutation.data, equals('result_42'));
        expect(observer.mutation.error, isNull);
      });
    });

    test('Mutation transitions from idle to error', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => throw Exception('failed'),
          ),
        );

        observer.mutate(42);
        async.flushMicrotasks();

        expect(observer.mutation.isError, isTrue);
        expect(observer.mutation.error, isA<Exception>());
        expect(observer.mutation.data, isNull);
      });
    });

    test('Concurrent mutation is rejected', () {
      fakeAsync((async) {
        var callCount = 0;
        final completer = Completer<String>();

        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) {
              callCount++;
              return completer.future;
            },
          ),
        );

        observer.mutate(1);
        observer.mutate(2);

        completer.complete('done');
        async.flushMicrotasks();

        expect(callCount, equals(1));
      });
    });

    test('Lifecycle callbacks fire in order with context on success', () {
      fakeAsync((async) {
        final calls = <String>[];

        final observer = MutationObserver<String, Exception, int, String>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
            onMutate: (int x) {
              calls.add('onMutate');
              return 'ctx_$x';
            },
            onSuccess: (data, vars, ctx) => calls.add('onSuccess:$ctx'),
            onError: (err, vars, ctx) => calls.add('onError:$ctx'),
            onSettled: (data, err, vars, ctx) => calls.add('onSettled:$ctx'),
          ),
        );

        observer.mutate(5);
        async.flushMicrotasks();

        expect(
            calls, equals(['onMutate', 'onSuccess:ctx_5', 'onSettled:ctx_5']));
      });
    });

    test('Lifecycle callbacks fire in order with context on error', () {
      fakeAsync((async) {
        final calls = <String>[];

        final observer = MutationObserver<String, Exception, int, String>(
          options: MutationOptions(
            mutationFn: (int x) async => throw Exception('fail'),
            onMutate: (int x) {
              calls.add('onMutate');
              return 'ctx_$x';
            },
            onSuccess: (data, vars, ctx) => calls.add('onSuccess:$ctx'),
            onError: (err, vars, ctx) => calls.add('onError:$ctx'),
            onSettled: (data, err, vars, ctx) => calls.add('onSettled:$ctx'),
          ),
        );

        observer.mutate(5);
        async.flushMicrotasks();

        expect(
            calls, equals(['onMutate', 'onError:ctx_5', 'onSettled:ctx_5']));
      });
    });

    test('mutateAsync returns data on success', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        String? result;
        observer.mutateAsync(42).then((data) => result = data);
        async.flushMicrotasks();

        expect(result, equals('result_42'));
      });
    });

    test('mutateAsync throws on error', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => throw Exception('fail'),
          ),
        );

        Object? caught;
        observer.mutateAsync(42).catchError((e) {
          caught = e;
          return null;
        });
        async.flushMicrotasks();

        expect(caught, isA<Exception>());
        expect(observer.mutation.isError, isTrue);
      });
    });

    test('reset() returns mutation to idle state', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        observer.mutate(1);
        async.flushMicrotasks();
        expect(observer.mutation.isSuccess, isTrue);

        observer.reset();

        expect(observer.mutation.isIdle, isTrue);
        expect(observer.mutation.data, isNull);
        expect(observer.mutation.error, isNull);
        expect(observer.mutation.submittedAt, isNull);
      });
    });

    test('submittedAt is set on mutate', () {
      fakeAsync((async) {
        var now = clock.now();
        withClock(Clock(() => now), () {
          final observer = MutationObserver<String, Exception, int, void>(
            options: MutationOptions(
              mutationFn: (int x) async => 'result_$x',
            ),
          );

          observer.mutate(1);
          expect(observer.mutation.submittedAt, equals(now));

          async.flushMicrotasks();
        });
      });
    });

    test('Mutation notifies subscribers on state changes', () {
      fakeAsync((async) {
        var notificationCount = 0;
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        observer.subscribe(1, () => notificationCount++);

        observer.mutate(1);
        async.flushMicrotasks();

        // onMutationUpdated + dispatch(mutate) + dispatch(success) = 3
        expect(notificationCount, equals(3));
      });
    });
  });

  group('QueryCache API', () {
    test('setQueryData creates a new cache entry', () {
      final cache = QueryCache();

      cache.setQueryData<int, Exception>(
          ['counter'], (prev) => (prev ?? 0) + 10);

      expect(cache.getQueryData<int, Exception>(['counter']), equals(10));
    });

    test('setQueryData updates existing entry with previous data', () {
      final cache = QueryCache();

      cache.setQueryData<int, Exception>(
          ['counter'], (prev) => (prev ?? 0) + 10);
      cache.setQueryData<int, Exception>(
          ['counter'], (prev) => (prev ?? 0) + 5);

      expect(cache.getQueryData<int, Exception>(['counter']), equals(15));
    });

    test('getQueryData returns null for missing key', () {
      final cache = QueryCache();

      expect(cache.getQueryData<int, Exception>(['missing']), isNull);
    });

    test('removeQueries with prefix match removes matching queries', () {
      final cache = QueryCache();

      cache.setQueryData<String, Exception>(['posts', 1], (_) => 'p1');
      cache.setQueryData<String, Exception>(['posts', 2], (_) => 'p2');
      cache.setQueryData<String, Exception>(['users', 1], (_) => 'u1');

      cache.removeQueries<String, Exception>(['posts']);

      expect(cache.getQueryData<String, Exception>(['posts', 1]), isNull);
      expect(cache.getQueryData<String, Exception>(['posts', 2]), isNull);
      expect(
          cache.getQueryData<String, Exception>(['users', 1]), equals('u1'));
    });

    test('removeQueries with exact match removes only exact key', () {
      final cache = QueryCache();

      cache.setQueryData<String, Exception>(['posts'], (_) => 'all');
      cache.setQueryData<String, Exception>(['posts', 1], (_) => 'p1');

      cache.removeQueries<String, Exception>(['posts'], exact: true);

      expect(cache.getQueryData<String, Exception>(['posts']), isNull);
      expect(
          cache.getQueryData<String, Exception>(['posts', 1]), equals('p1'));
    });

    test('invalidateQueries with prefix match marks matching queries', () {
      final cache = QueryCache();

      cache.setQueryData<String, Exception>(['posts', 1], (_) => 'p1');
      cache.setQueryData<String, Exception>(['posts', 2], (_) => 'p2');
      cache.setQueryData<String, Exception>(['users', 1], (_) => 'u1');

      cache.invalidateQueries(['posts']);

      final q1 = cache.get<String, Exception>(QueryKey(['posts', 1]));
      final q2 = cache.get<String, Exception>(QueryKey(['posts', 2]));
      final q3 = cache.get<String, Exception>(QueryKey(['users', 1]));

      expect(q1.isInvalidated, isTrue);
      expect(q2.isInvalidated, isTrue);
      expect(q3.isInvalidated, isFalse);
    });

    test('invalidateQueries with exact match marks only exact key', () {
      final cache = QueryCache();

      cache.setQueryData<String, Exception>(['posts'], (_) => 'all');
      cache.setQueryData<String, Exception>(['posts', 1], (_) => 'p1');

      cache.invalidateQueries(['posts'], exact: true);

      final q1 = cache.get<String, Exception>(QueryKey(['posts']));
      final q2 = cache.get<String, Exception>(QueryKey(['posts', 1]));

      expect(q1.isInvalidated, isTrue);
      expect(q2.isInvalidated, isFalse);
    });

    test('isFetching tracks currently fetching queries', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final completer = Completer<int>();

        final o1 = QueryObserver<int, Exception>(
          cache: cache,
          queryKey: QueryKey(['q1']),
          queryFn: () => completer.future,
        );

        expect(cache.isFetching, equals(0));

        o1.initialize();
        expect(cache.isFetching, equals(1));

        completer.complete(42);
        async.flushMicrotasks();

        expect(cache.isFetching, equals(0));
      });
    });
  });
}
