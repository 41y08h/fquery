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
  });
}
