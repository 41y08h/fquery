import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/devtools.dart';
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

    test('refetchQuery, invalidateQuery, resetQuery, and removeQuery manage entries', () {
      fakeAsync((async) {
        final cache = QueryCache();
        var fetchCount = 0;
        final observer = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['items']),
          queryFn: () async {
            fetchCount++;
            return 'v$fetchCount';
          },
          refetchOnMount: RefetchOnMount.never,
          cacheDuration: const Duration(seconds: 10),
        );

        expect(cache.refetchQuery(QueryKey(['missing'])), isFalse);

        observer.subscribe(1, () {});
        observer.initialize();
        async.flushMicrotasks();
        expect(fetchCount, equals(1));
        expect(cache.getQueryData<String, Exception>(['items']), equals('v1'));

        // Invalidate sets flag & emits event
        cache.invalidateQuery(QueryKey(['items']));
        expect(
          cache.get<String, Exception>(QueryKey(['items'])).isInvalidated,
          isTrue,
        );
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.queryInvalidated),
          isTrue,
        );

        // Refetch runs enabled observer
        expect(cache.refetchQuery(QueryKey(['items'])), isTrue);
        async.flushMicrotasks();
        expect(fetchCount, equals(2));
        expect(cache.getQueryData<String, Exception>(['items']), equals('v2'));

        // Reset clears data and refetches while active observer exists
        cache.resetQuery(QueryKey(['items']));
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.queryReset),
          isTrue,
        );
        async.flushMicrotasks();
        expect(fetchCount, equals(3));
        expect(cache.getQueryData<String, Exception>(['items']), equals('v3'));

        // removeQuery resets & refetches when active observer remains
        cache.removeQuery(QueryKey(['items']));
        async.flushMicrotasks();
        expect(fetchCount, equals(4));
        expect(cache.getQueryData<String, Exception>(['items']), equals('v4'));

        // removeQuery removes completely when inactive
        observer.dispose();
        expect(cache.refetchQuery(QueryKey(['items'])), isFalse);
        cache.removeQuery(QueryKey(['items']));
        expect(cache.entries, isEmpty);
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.queryRemoved),
          isTrue,
        );
      });
    });

    test('toggleSimulateLoading and toggleSimulateError toggle and restore snapshots', () {
      fakeAsync((async) {
        final cache = QueryCache();
        var fetchCount = 0;
        final observer = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['sim']),
          queryFn: () async {
            fetchCount++;
            return 'data_$fetchCount';
          },
          refetchOnMount: RefetchOnMount.never,
        );

        observer.subscribe(1, () {});
        observer.initialize();
        async.flushMicrotasks();
        expect(cache.getQueryData<String, Exception>(['sim']), equals('data_1'));

        // Simulate loading -> hides data & sets loading flags
        expect(cache.toggleSimulateLoading(QueryKey(['sim'])), isTrue);
        var entry = cache.entries.single;
        expect(entry.isSimulatedLoading, isTrue);
        expect(entry.isSimulatedError, isFalse);
        expect(entry.query.isLoading, isTrue);
        expect(entry.query.data, isNull);

        // Toggle loading off -> restores snapshot
        expect(cache.toggleSimulateLoading(QueryKey(['sim'])), isTrue);
        entry = cache.entries.single;
        expect(entry.isSimulatedLoading, isFalse);
        expect(entry.query.isSuccess, isTrue);
        expect(entry.query.data, equals('data_1'));

        // Simulate loading, then refetchQuery clears simulation and fetches v2
        expect(cache.toggleSimulateLoading(QueryKey(['sim'])), isTrue);
        expect(cache.refetchQuery(QueryKey(['sim'])), isTrue);
        async.flushMicrotasks();
        entry = cache.entries.single;
        expect(entry.isSimulatedLoading, isFalse);
        expect(entry.query.data, equals('data_2'));

        // Simulate error -> sets Exception error & restores on second toggle
        final errResult = cache.toggleSimulateError(
          QueryKey(['sim']),
          message: 'boom',
        );
        expect(errResult, isNull);
        entry = cache.entries.single;
        expect(entry.isSimulatedError, isTrue);
        expect(entry.query.isError, isTrue);
        expect(entry.query.error.toString(), contains('boom'));

        expect(cache.toggleSimulateError(QueryKey(['sim'])), isNull);
        entry = cache.entries.single;
        expect(entry.isSimulatedError, isFalse);
        expect(entry.query.isSuccess, isTrue);
        expect(entry.query.data, equals('data_2'));

        observer.dispose();
      });
    });

    test('toggleSimulateError handles narrower TError subclasses gracefully', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final observer = QueryObserver<String, _NarrowError>(
          cache: cache,
          queryKey: QueryKey(['narrow']),
          queryFn: () async => 'ok',
        );
        observer.subscribe(1, () {});
        observer.initialize();
        async.flushMicrotasks();

        final errorMsg = cache.toggleSimulateError(QueryKey(['narrow']));
        expect(errorMsg, isNotNull);
        expect(cache.entries.single.isSimulatedError, isFalse);
        expect(cache.entries.single.query.isSuccess, isTrue);
        expect(cache.entries.single.query.data, equals('ok'));

        observer.dispose();
      });
    });

    test('updateQueryDataFromInspector edits compatible data and rejects incompatible types', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final observer = QueryObserver<int, Exception>(
          cache: cache,
          queryKey: QueryKey(['count']),
          queryFn: () async => 42,
        );
        observer.subscribe(1, () {});
        observer.initialize();
        async.flushMicrotasks();

        expect(
          cache.updateQueryDataFromInspector(QueryKey(['count']), 99),
          isNull,
        );
        expect(cache.getQueryData<int, Exception>(['count']), equals(99));
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.queryDataUpdated),
          isTrue,
        );

        final typeError = cache.updateQueryDataFromInspector(
          QueryKey(['count']),
          'not-an-int',
        );
        expect(typeError, isNotNull);
        expect(typeError, contains('int'));
        expect(cache.getQueryData<int, Exception>(['count']), equals(99));

        observer.dispose();
      });
    });

    test('MutationObserver tracking, clearMutations, and bounded timeline events', () {
      fakeAsync((async) {
        final cache = QueryCache();
        var notifications = 0;
        void listener() => notifications++;
        cache.addInspectionListener(listener);

        final okObserver = MutationObserver<String, Exception, String, void>(
          cache: cache,
          debugLabel: 'saveNote',
          options: MutationOptions(
            mutationFn: (text) async => 'saved:$text',
          ),
        );
        final errObserver = MutationObserver<String, Exception, int, void>(
          cache: cache,
          options: MutationOptions(
            mutationFn: (id) async => throw Exception('fail_$id'),
          ),
        );

        expect(cache.mutations, isEmpty);
        okObserver.reset();
        expect(cache.mutations, isEmpty);
        expect(cache.events, isEmpty);

        okObserver.mutate('hello');
        async.flushMicrotasks();

        final okEntry =
            cache.mutations.firstWhere((m) => m.label == 'saveNote');
        expect(okEntry.displayLabel, equals('saveNote'));
        expect(okEntry.status, equals(MutationStatus.success));
        expect(okEntry.variables, equals('hello'));
        expect(okEntry.data, equals('saved:hello'));
        expect(okEntry.isActive, isTrue);

        errObserver.mutate(7);
        async.flushMicrotasks();
        expect(cache.mutations.length, equals(2));
        final errEntry = cache.mutations.firstWhere((m) => m.label == null);
        expect(errEntry.displayLabel, startsWith('Mutation #'));
        expect(errEntry.status, equals(MutationStatus.error));
        expect(errEntry.variables, equals(7));
        expect(errEntry.error.toString(), contains('fail_7'));

        okObserver.reset();
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.mutationStarted),
          isTrue,
        );
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.mutationSuccess),
          isTrue,
        );
        expect(
          cache.events.any(
            (e) => e.type == QueryCacheEventType.mutationError && e.isError,
          ),
          isTrue,
        );
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.mutationReset),
          isTrue,
        );

        // Disposing an unmutated idle observer does not add an entry
        final idleDisposed = MutationObserver<int, Exception, int, void>(
          cache: cache,
          debugLabel: 'neverUsed',
          options: MutationOptions(mutationFn: (v) async => v),
        );
        idleDisposed.dispose();
        expect(
          cache.mutations.where((m) => m.label == 'neverUsed'),
          isEmpty,
        );

        // Disposing a mutated observer marks it inactive; clearMutations drops inactive entries
        errObserver.dispose();
        expect(
          cache.mutations.firstWhere((m) => m.label == null).isActive,
          isFalse,
        );
        cache.clearMutations();
        expect(cache.mutations.length, equals(1));
        expect(cache.mutations.single.label, equals('saveNote'));

        // Executed inactive mutations are pruned at max 50
        for (var i = 0; i < 55; i++) {
          final temp = MutationObserver<int, Exception, int, void>(
            cache: cache,
            debugLabel: 'temp_$i',
            options: MutationOptions(mutationFn: (v) async => v),
          );
          temp.mutate(i);
          async.flushMicrotasks();
          temp.dispose();
        }
        final inactiveCount = cache.mutations.where((m) => !m.isActive).length;
        expect(inactiveCount, equals(50));

        // Events are capped at 200 newest-first and clearEvents empties them
        cache.setQueryData<int, Exception>(['counter'], (_) => 0);
        for (var i = 0; i < 210; i++) {
          cache.invalidateQuery(QueryKey(['counter']));
        }
        expect(cache.events.length, equals(200));
        expect(cache.events.first.id, greaterThan(cache.events.last.id));
        expect(notifications, greaterThan(0));

        cache.clearEvents();
        expect(cache.events, isEmpty);

        okObserver.dispose();
        cache.removeInspectionListener(listener);
      });
    });

    test(
        'setQueryEnabled and toggleQueryEnabled manage active observers, cancel in-flight fetches, and preserve overrides',
        () {
      fakeAsync((async) {
        final cache = QueryCache();
        expect(cache.toggleQueryEnabled(QueryKey(['missing'])), isFalse);

        var fetchCount = 0;
        Future<String> queryFn() async {
          fetchCount++;
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return 'val_$fetchCount';
        }

        final key = QueryKey<String, Exception>(['toggle']);
        final observer = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: key,
          queryFn: queryFn,
          refetchOnMount: RefetchOnMount.never,
        );
        observer.subscribe(1, () {});
        observer.initialize();
        expect(cache.entries.single.query.isFetching, isTrue);

        // Disabling mid-fetch cancels fetch and sets enabledObserverCount to 0
        expect(cache.toggleQueryEnabled(key), isTrue);
        expect(observer.enabled, isFalse);
        expect(cache.entries.single.enabledObserverCount, equals(0));
        expect(cache.entries.single.query.isFetching, isFalse);
        expect(cache.refetchQuery(key), isFalse);
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.queryDisabled),
          isTrue,
        );
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.fetchCancelled),
          isTrue,
        );

        async.elapse(const Duration(milliseconds: 60));
        expect(cache.getQueryData<String, Exception>(['toggle']), isNull);

        // Unchanged app option update preserves DevTools disabled override
        observer.updateOptions(
          QueryOptions(queryKey: key, queryFn: queryFn, enabled: true),
        );
        expect(observer.enabled, isFalse);

        // Re-enabling triggers initial fetch
        expect(cache.toggleQueryEnabled(key), isTrue);
        expect(observer.enabled, isTrue);
        expect(cache.entries.single.enabledObserverCount, equals(1));
        async.elapse(const Duration(milliseconds: 60));
        expect(
          cache.getQueryData<String, Exception>(['toggle']),
          equals('val_2'),
        );
        expect(
          cache.events.any((e) => e.type == QueryCacheEventType.queryEnabled),
          isTrue,
        );

        // Explicit app-level enabled transition clears DevTools override
        observer.updateOptions(
          QueryOptions(queryKey: key, queryFn: queryFn, enabled: false),
        );
        expect(observer.enabled, isFalse);

        // Disposing leaves inactive entry where toggleQueryEnabled returns false
        observer.dispose();
        expect(cache.toggleQueryEnabled(key), isFalse);

        // Also works on InfiniteQueryObserver
        var infiniteCalls = 0;
        final infKey = QueryKey<InfiniteQueryData<String, int>, Exception>(
          ['inf_toggle'],
        );
        final infObserver = InfiniteQueryObserver<String, Exception, int>(
          cache: cache,
          queryKey: infKey,
          enabled: false,
          initialPageParam: 1,
          getNextPageParam: (last, all, param, allParams) => null,
          queryFn: (page) async {
            infiniteCalls++;
            return 'page_$page';
          },
        );
        infObserver.subscribe(1, () {});
        infObserver.initialize();
        expect(infiniteCalls, equals(0));
        expect(cache.toggleQueryEnabled(infKey), isTrue);
        async.flushMicrotasks();
        expect(infiniteCalls, equals(1));
        expect(cache.toggleQueryEnabled(infKey), isTrue);
        expect(infObserver.enabled, isFalse);
        infObserver.dispose();
      });
    });
  });
}

class _NarrowError implements Exception {}
