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
  });
}
