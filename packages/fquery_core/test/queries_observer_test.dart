import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
  group('QueriesObserver', () {
    test('initializes and fetches multiple queries in parallel', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final queriesObserver = QueriesObserver<String, Exception>(cache: cache);

        queriesObserver.setOptions([
          QueryOptions(
            queryKey: QueryKey(['q1']),
            queryFn: () => 'data_q1',
          ),
          QueryOptions(
            queryKey: QueryKey(['q2']),
            queryFn: () => 'data_q2',
          ),
        ]);

        async.flushMicrotasks();

        expect(queriesObserver.observers.length, equals(2));
        expect(queriesObserver.observers[0].query.data, equals('data_q1'));
        expect(queriesObserver.observers[1].query.data, equals('data_q2'));
      });
    });

    test('notifies subscribers when any child observer changes state', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final queriesObserver = QueriesObserver<int, Exception>(cache: cache);
        var notificationCount = 0;

        queriesObserver.subscribe(1, () {
          notificationCount++;
        });

        queriesObserver.setOptions([
          QueryOptions(
            queryKey: QueryKey(['q1']),
            queryFn: () => 10,
          ),
          QueryOptions(
            queryKey: QueryKey(['q2']),
            queryFn: () => 20,
          ),
        ]);

        async.flushMicrotasks();

        // Receives notifications as child queries transition to fetch and success
        expect(notificationCount, greaterThan(0));
      });
    });

    test('reconciles options: reuses existing observers and disposes removed', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final queriesObserver = QueriesObserver<String, Exception>(cache: cache);

        // Initial 2 queries
        queriesObserver.setOptions([
          QueryOptions(
            queryKey: QueryKey(['keep']),
            queryFn: () => 'v1',
          ),
          QueryOptions(
            queryKey: QueryKey(['remove']),
            queryFn: () => 'to_remove',
          ),
        ]);
        async.flushMicrotasks();

        final initialKeepObserver = queriesObserver.observers[0];

        // Update: keep ['keep'], remove ['remove'], add ['add']
        queriesObserver.setOptions([
          QueryOptions(
            queryKey: QueryKey(['keep']),
            queryFn: () => 'v1_updated',
          ),
          QueryOptions(
            queryKey: QueryKey(['add']),
            queryFn: () => 'newly_added',
          ),
        ]);
        async.flushMicrotasks();

        expect(queriesObserver.observers.length, equals(2));
        // The observer for ['keep'] was reused and not recreated
        expect(queriesObserver.observers[0], same(initialKeepObserver));
        expect(queriesObserver.observers[1].queryKey, equals(QueryKey(['add'])));
        expect(queriesObserver.observers[1].query.data, equals('newly_added'));
      });
    });

    test('dispose() disposes all child observers', () {
      fakeAsync((async) {
        final cache = QueryCache();
        final queriesObserver = QueriesObserver<String, Exception>(cache: cache);

        queriesObserver.setOptions([
          QueryOptions(
            queryKey: QueryKey(['q1']),
            queryFn: () => '1',
            cacheDuration: const Duration(milliseconds: 10),
          ),
        ]);
        async.flushMicrotasks();

        queriesObserver.dispose();

        // Cache dismantles the child observer; after cacheDuration, query is garbage collected
        async.elapse(const Duration(milliseconds: 15));
        expect(cache.queries, isEmpty);
      });
    });
  });
}
