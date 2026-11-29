import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
  group('QueryCache Notifications', () {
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
  });

  group('QueryCache API', () {
    test('get() throws QueryNotFoundException for non-existent query', () {
      final cache = QueryCache();

      expect(
        () => cache.get<String, Exception>(QueryKey(['non_existent'])),
        throwsA(isA<QueryNotFoundException>()),
      );
    });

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

    test('removeQueries cancels active GC timers', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final obs = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['gc_remove']),
          queryFn: () => 'data',
          cacheDuration: const Duration(milliseconds: 100),
        );

        cache.dismantle(obs);
        // Query is in GC countdown
        expect(cache.queries, isNotEmpty);

        // Explicit removal cancels timer and removes immediately
        cache.removeQueries(['gc_remove'], exact: true);
        expect(cache.queries, isEmpty);

        // Advancing time should not throw or cause issues
        async.elapse(const Duration(milliseconds: 150));
        expect(cache.queries, isEmpty);
      });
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

    test('invalidateQueries with exact: true matches maps with different key order', () {
      final cache = QueryCache();

      cache.setQueryData<String, Exception>(
        ['posts', {'id': 1, 'tag': 'news'}],
        (_) => 'post1',
      );

      cache.invalidateQueries(
        ['posts', {'tag': 'news', 'id': 1}],
        exact: true,
      );

      final q = cache.get<String, Exception>(
        QueryKey(['posts', {'id': 1, 'tag': 'news'}]),
      );
      expect(q.isInvalidated, isTrue);
    });

    test('removeQueries with exact: true matches maps with different key order', () {
      final cache = QueryCache();

      cache.setQueryData<String, Exception>(
        ['posts', {'id': 1, 'tag': 'news'}],
        (_) => 'post1',
      );

      cache.removeQueries(
        ['posts', {'tag': 'news', 'id': 1}],
        exact: true,
      );

      expect(cache.queries, isEmpty);
    });

    test('removeQueries rebuilds query and refetches when observer is actively subscribed', () async {
      final cache = QueryCache();
      var fetchCount = 0;

      final observer = QueryObserver<String, Exception>(
        cache: cache,
        queryKey: QueryKey(['profile']),
        queryFn: () {
          fetchCount++;
          return 'user_v$fetchCount';
        },
      );

      // Initial fetch
      await observer.fetch();
      expect(observer.query.data, equals('user_v1'));
      expect(observer.query.isSuccess, isTrue);

      // Call removeQueries while observer is actively subscribed
      cache.removeQueries(['profile'], exact: true);

      // Give microtasks time to execute refetch
      await Future.delayed(const Duration(milliseconds: 20));

      expect(observer.query.data, equals('user_v2'));
      expect(observer.query.isSuccess, isTrue);
      expect(fetchCount, equals(2));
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

    test('entries and inspection listeners track lifecycle accurately', () {
      fakeAsync((async) {
        final cache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: const Duration(seconds: 10),
          ),
        );
        var listenerCalls = 0;
        void listener() => listenerCalls++;

        cache.addInspectionListener(listener);
        cache.addInspectionListener(listener); // duplicate add ignored

        expect(cache.entries, isEmpty);

        final o1 = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['inspect']),
          staleDuration: const Duration(seconds: 5),
          queryFn: () async => 'hello',
        );

        expect(listenerCalls, equals(1));
        expect(cache.entries.length, equals(1));
        expect(cache.entries.first.observerCount, equals(1));
        expect(cache.entries.first.enabledObserverCount, equals(1));
        expect(cache.entries.first.staleDuration, const Duration(seconds: 5));
        expect(cache.entries.first.isGcScheduled, isFalse);

        // Read-only build without new observer must not emit inspection events
        final callsBeforeRead = listenerCalls;
        cache.build<String, Exception>(queryKey: QueryKey(['inspect']));
        expect(listenerCalls, equals(callsBeforeRead));

        o1.initialize();
        async.flushMicrotasks();

        final resolved = cache.entries.first;
        expect(resolved.query.data, equals('hello'));
        expect(resolved.isStale(resolved.query.dataUpdatedAt), isFalse);
        expect(
          resolved.isStale(
            resolved.query.dataUpdatedAt!.add(const Duration(seconds: 6)),
          ),
          isTrue,
        );

        // Detach observer -> inactive + GC timer scheduled
        o1.dispose();
        final detached = cache.entries.first;
        expect(detached.observerCount, equals(0));
        expect(detached.isActive, isFalse);
        expect(detached.isGcScheduled, isTrue);

        // GC runs after cacheDuration and removes entry
        async.elapse(const Duration(seconds: 10));
        expect(cache.entries, isEmpty);

        cache.removeInspectionListener(listener);
      });
    });
  });
}
