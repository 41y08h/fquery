import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('InfiniteQueryBuilder', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('fetches initial page and subsequent pages on fetchNextPage',
        (tester) async {
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: InfiniteQueryBuilder<String, Exception, int>(
            InfiniteQueryOptions(
              queryKey: QueryKey(['infinite-builder-test']),
              queryFn: (page) async => 'Page $page',
              initialPageParam: 1,
              cacheDuration: Duration.zero,
              getNextPageParam: (lastPage, allPages, lastParam, allParams) {
                return lastParam < 3 ? lastParam + 1 : null;
              },
            ),
            builder: (context, query) {
              if (query.isLoading) {
                return const Text('loading', textDirection: TextDirection.ltr);
              }

              final pages = query.data?.pages ?? [];
              return Column(
                textDirection: TextDirection.ltr,
                children: [
                  Text('pageCount: ${pages.length}', textDirection: TextDirection.ltr),
                  ...pages.map((p) => Text(p, textDirection: TextDirection.ltr)),
                  if (query.hasNextPage)
                    GestureDetector(
                      onTap: query.fetchNextPage,
                      child: const Text('next', textDirection: TextDirection.ltr),
                    ),
                ],
              );
            },
          ),
        ),
      );

      // Initial frame is loading
      expect(find.text('loading'), findsOneWidget);

      // Resolve initial page
      await tester.pump();
      expect(find.text('pageCount: 1'), findsOneWidget);
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('next'), findsOneWidget);

      // Fetch next page
      await tester.tap(find.text('next'));
      await tester.pump();

      expect(find.text('pageCount: 2'), findsOneWidget);
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('next'), findsOneWidget);

      // Fetch 3rd page (last page)
      await tester.tap(find.text('next'));
      await tester.pump();

      expect(find.text('pageCount: 3'), findsOneWidget);
      expect(find.text('Page 3'), findsOneWidget);
      // hasNextPage should now be false because lastParam is 3
      expect(find.text('next'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
        'clears isFetching and does not throw when fetching InfiniteQueryBuilder unmounts alongside shared observers',
        (tester) async {
      final key = QueryKey<InfiniteQueryData<String, int>, Exception>(
        ['infinite-shared-unmount'],
      );

      Widget buildTree({required bool includeFirst}) {
        return CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              IsFetchingBuilder(
                builder: (context, count) =>
                    Text('fetching: $count', textDirection: TextDirection.ltr),
              ),
              if (includeFirst)
                InfiniteQueryBuilder<String, Exception, int>(
                  InfiniteQueryOptions(
                    queryKey: key,
                    queryFn: (page) async {
                      await Future.delayed(const Duration(milliseconds: 80));
                      return 'Page $page';
                    },
                    initialPageParam: 1,
                    getNextPageParam: (lastPage, allPages, lastParam, allParams) =>
                        null,
                  ),
                  builder: (context, query) => Text(
                    'first: ${query.isFetching}',
                    textDirection: TextDirection.ltr,
                  ),
                ),
            ],
          ),
        );
      }

      await tester.pumpWidget(buildTree(includeFirst: true));
      await tester.pump();
      expect(find.text('fetching: 1'), findsOneWidget);

      await tester.pumpWidget(buildTree(includeFirst: false));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('fetching: 0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });
}
