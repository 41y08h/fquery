import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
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

    test('in-flight fetch deduplication prevents duplicate calls', () {
      fakeAsync((async) {
        final cache = QueryCache();
        var callCount = 0;

        final o1 = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['dedup']),
          queryFn: () async {
            callCount++;
            await Future.delayed(const Duration(milliseconds: 100));
            return 'done';
          },
        );

        o1.initialize();
        expect(o1.query.isFetching, isTrue);
        expect(callCount, equals(1));

        // Call fetch again while first is still in flight
        o1.fetch();
        expect(callCount, equals(1));

        async.elapse(const Duration(milliseconds: 100));
        expect(o1.query.isFetching, isFalse);
        expect(o1.query.data, equals('done'));
      });
    });

    test('multiple observers on the same queryKey share cache state', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final o1 = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['shared']),
          queryFn: () => 'shared_value',
        );

        o1.initialize();
        async.flushMicrotasks();

        expect(o1.query.data, equals('shared_value'));

        // Second observer created for the same key sees existing data immediately
        final o2 = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['shared']),
          queryFn: () => 'different_value',
        );

        expect(o2.query.data, equals('shared_value'));
        expect(o2.query.isSuccess, isTrue);
      });
    });

    test('isReadOnly observer does not subscribe to cache notifications', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final oReadOnly = QueryObserver<String, Exception>(
          isReadOnly: true,
          cache: cache,
          queryKey: QueryKey(['readonly']),
          queryFn: () => 'data',
        );

        var notified = false;
        oReadOnly.subscribe(1, () => notified = true);

        // Manually update cache via setQueryData
        cache.setQueryData<String, Exception>(['readonly'], (_) => 'new_data');

        // Read-only observer does not receive cache notifications
        expect(notified, isFalse);
        // But query property reflects the updated data from cache
        expect(oReadOnly.query.data, equals('new_data'));
      });
    });

    test(
        'disposed observer is unsubscribed from scope and does not refetch on invalidation',
        () {
      fakeAsync((async) {
        final cache = QueryCache();
        var fetchCount = 0;

        final observer = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['todos_disposed']),
          queryFn: () {
            fetchCount++;
            return 'todos_data';
          },
        );

        observer.initialize();
        async.flushMicrotasks();
        expect(fetchCount, equals(1));

        // Dispose the observer
        observer.dispose();

        // Invalidate in cache
        cache.invalidateQueries(['todos_disposed']);
        async.flushMicrotasks();

        // Should NOT refetch because observer was disposed
        expect(fetchCount, equals(1));
      });
    });

    test('setting refetchInterval to null cancels active interval timer', () {
      fakeAsync((async) {
        final cache = QueryCache();
        var fetchCount = 0;

        final observer = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['polling_cancel']),
          refetchInterval: const Duration(milliseconds: 100),
          queryFn: () {
            fetchCount++;
            return 'data';
          },
        );

        observer.initialize();
        async.flushMicrotasks();
        expect(fetchCount, equals(1));

        // Advance 100ms -> should refetch
        async.elapse(const Duration(milliseconds: 100));
        expect(fetchCount, equals(2));

        // Now disable refetchInterval by setting to null
        observer.updateOptions(
          QueryOptions(
            queryKey: observer.queryKey,
            queryFn: observer.queryFn,
            refetchInterval: null,
          ),
        );

        // Advance another 200ms -> timer must be cancelled, no more refetches
        async.elapse(const Duration(milliseconds: 200));
        expect(fetchCount, equals(2));
      });
    });

    group('updateOptions - enabled and cancellation', () {
      test('should reflect enabled changes when updateOptions is called', () {
        final cache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: Duration.zero,
          ),
        );

        final observer = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['test-enabled-opt']),
          queryFn: () => 'data',
          enabled: true,
        );

        expect(observer.enabled, isTrue);

        observer.updateOptions(QueryOptions(
          queryKey: QueryKey(['test-enabled-opt']),
          queryFn: () => 'data',
          enabled: false,
        ));
        expect(observer.enabled, isFalse);

        observer.updateOptions(QueryOptions(
          queryKey: QueryKey(['test-enabled-opt']),
          queryFn: () => 'data',
          enabled: true,
        ));
        expect(observer.enabled, isTrue);

        observer.dispose();
      });

      test('should cancel fetch when enabled changes from true to false', () async {
        final cache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: Duration.zero,
          ),
        );

        final observer = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['test-cancel-opt']),
          queryFn: () async {
            await Future.delayed(const Duration(milliseconds: 100));
            return 'data';
          },
          enabled: true,
        );

        observer.updateOptions(QueryOptions(
          queryKey: QueryKey(['test-cancel-opt']),
          queryFn: () => 'data',
          enabled: false,
        ));

        await observer.fetch();
        expect(observer.query.isFetching, isFalse);
        observer.dispose();
      });

      test('should call initialize when enabled changes from false to true', () {
        final cache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: Duration.zero,
          ),
        );

        final observer = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['test-enable-opt']),
          queryFn: () => 'data',
          enabled: false,
        );

        expect(observer.enabled, isFalse);

        observer.updateOptions(QueryOptions(
          queryKey: QueryKey(['test-enable-opt']),
          queryFn: () => 'data',
          enabled: true,
        ));

        expect(observer.enabled, isTrue);
        observer.dispose();
      });

      test('disposed observer ignores initialize, updateOptions, and async completion',
          () {
        fakeAsync((async) {
          final cache = QueryCache();
          var fetchCount = 0;

          final observer = QueryObserver<String, Exception>(
            cache: cache,
            queryKey: QueryKey(['disposed-guard']),
            queryFn: () async {
              fetchCount++;
              await Future.delayed(const Duration(milliseconds: 50));
              return 'late-data';
            },
          );

          observer.dispose();
          observer.initialize();
          observer.fetch();
          observer.updateOptions(
            QueryOptions(
              queryKey: observer.queryKey,
              queryFn: observer.queryFn,
              enabled: true,
              refetchInterval: const Duration(milliseconds: 50),
            ),
          );
          async.elapse(const Duration(milliseconds: 200));

          expect(fetchCount, equals(0));
          expect(observer.query.data, isNull);
          expect(observer.query.isFetching, isFalse);
        });
      });
    });
  });
}
