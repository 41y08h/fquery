import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('Instance wrappers', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('QueryInstance.of returns query snapshot from cache',
        (tester) async {
      final key = QueryKey<String, Exception>(['instance-query']);
      cache.setQueryData<String, Exception>(['instance-query'], (old) => 'cached-value');

      late QueryResult<String, Exception> result;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Builder(
            builder: (context) {
              result = QueryInstance.of(
                context,
                QueryOptions<String, Exception>(
                  queryKey: key,
                  queryFn: () async => 'unused',
                  cacheDuration: Duration.zero,
                ),
              );
              return Text('data: ${result.data}',
                  textDirection: TextDirection.ltr);
            },
          ),
        ),
      );

      expect(result.data, equals('cached-value'));
      expect(find.text('data: cached-value'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
        'InfiniteQueryInstance.of returns infinite query snapshot from cache',
        (tester) async {
      final key = QueryKey<InfiniteQueryData<String, int>, Exception>(
          ['instance-infinite']);
      final testData = InfiniteQueryData<String, int>(
        pages: ['page1', 'page2'],
        pageParams: [1, 2],
      );
      cache.setQueryData<InfiniteQueryData<String, int>, Exception>(
          ['instance-infinite'], (old) => testData);

      late InfiniteQueryResult<String, Exception, int> result;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Builder(
            builder: (context) {
              result = InfiniteQueryInstance.of<String, Exception, int>(
                context,
                InfiniteQueryOptions<String, Exception, int>(
                  queryKey: key,
                  queryFn: (page) async => 'unused',
                  initialPageParam: 1,
                  getNextPageParam: (last, all, lp, ap) =>
                      all.length < 3 ? lp + 1 : null,
                  getPreviousPageParam: (first, all, fp, ap) =>
                      fp > 1 ? fp - 1 : null,
                  cacheDuration: Duration.zero,
                ),
              );
              return Text('pages: ${result.data?.pages.length}',
                  textDirection: TextDirection.ltr);
            },
          ),
        ),
      );

      expect(result.data?.pages, equals(['page1', 'page2']));
      expect(result.hasNextPage, isTrue);
      expect(result.hasPreviousPage, isFalse);
      expect(find.text('pages: 2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('QueriesInstance.of returns snapshots for query options',
        (tester) async {
      final key1 = QueryKey<String, Exception>(['inst-q1']);
      final key2 = QueryKey<String, Exception>(['inst-q2']);
      cache.setQueryData<String, Exception>(['inst-q1'], (old) => 'data-1');
      cache.setQueryData<String, Exception>(['inst-q2'], (old) => 'data-2');

      late List<QueryResult<String, Exception>> results;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Builder(
            builder: (context) {
              results = QueriesInstance.of<String, Exception>(
                context,
                [
                  QueryOptions<String, Exception>(
                    queryKey: key1,
                    queryFn: () async => 'unused1',
                    cacheDuration: Duration.zero,
                  ),
                  QueryOptions<String, Exception>(
                    queryKey: key2,
                    queryFn: () async => 'unused2',
                    cacheDuration: Duration.zero,
                  ),
                ],
              );
              return Text('count: ${results.length}',
                  textDirection: TextDirection.ltr);
            },
          ),
        ),
      );

      expect(results.length, equals(2));
      expect(results[0].data, equals('data-1'));
      expect(results[1].data, equals('data-2'));
      expect(find.text('count: 2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
