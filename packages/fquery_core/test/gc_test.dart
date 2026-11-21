import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
  group('Garbage Collection', () {
    test('GC uses the longest cache duration of the lifetime', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final firstObs = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['gc']),
          queryFn: () {
            return 1;
          },
          cacheDuration: const Duration(milliseconds: 10),
        );

        final secondObs = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['gc']),
          queryFn: () {
            return 2;
          },
          cacheDuration: const Duration(milliseconds: 30),
        );

        cache.dismantle(secondObs);
        cache.dismantle(firstObs);

        async.elapse(const Duration(milliseconds: 20));
        expect(cache.queries, isNotEmpty);

        async.elapse(const Duration(milliseconds: 20));
        expect(cache.queries, isEmpty);
      });
    });

    test('GC is cancelled when a new observer attaches before timer expires', () {
      fakeAsync((async) {
        final cache = QueryCache();

        final firstObs = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['gc_cancel']),
          queryFn: () => 1,
          cacheDuration: const Duration(milliseconds: 50),
        );

        // Dismantle first observer, scheduling GC in 50ms
        cache.dismantle(firstObs);

        // Advance 25ms (GC timer is halfway)
        async.elapse(const Duration(milliseconds: 25));
        expect(cache.queries, isNotEmpty);

        // Second observer attaches to the same key, cancelling GC
        final secondObs = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['gc_cancel']),
          queryFn: () => 2,
          cacheDuration: const Duration(milliseconds: 50),
        );

        // Advance another 50ms (first timer would have expired at 50ms)
        async.elapse(const Duration(milliseconds: 50));
        expect(cache.queries, isNotEmpty);

        // Now dismantle the second observer
        cache.dismantle(secondObs);
        async.elapse(const Duration(milliseconds: 60));
        expect(cache.queries, isEmpty);
      });
    });

    test('GC uses DefaultQueryOptions.cacheDuration when observer does not specify one', () {
      fakeAsync((async) {
        final cache = QueryCache(
          defaultQueryOptions: DefaultQueryOptions(
            cacheDuration: const Duration(milliseconds: 40),
          ),
        );

        final obs = QueryObserver(
          cache: cache,
          queryKey: QueryKey(['gc_default']),
          queryFn: () => 'data',
        );

        cache.dismantle(obs);

        async.elapse(const Duration(milliseconds: 20));
        expect(cache.queries, isNotEmpty);

        async.elapse(const Duration(milliseconds: 25));
        expect(cache.queries, isEmpty);
      });
    });
  });
}
