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
  });
}
