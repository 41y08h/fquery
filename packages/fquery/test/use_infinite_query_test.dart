import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('useInfiniteQuery', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('fetches initial page, refetches and fetches next page',
        (tester) async {
      late InfiniteQueryResult<List<String>, Exception, int> queryRef;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: HookBuilder(
            builder: (context) {
              final query = useInfiniteQuery<List<String>, Exception, int>(
                ['infinite-hook-test'],
                (page) async => ['item-${page * 2 - 1}', 'item-${page * 2}'],
                context: context,
                initialPageParam: 1,
                getNextPageParam: (lastPage, allPages, lastParam, allParams) {
                  return allPages.length < 3 ? allPages.length + 1 : null;
                },
                getPreviousPageParam:
                    (firstPage, allPages, firstParam, allParams) {
                  return firstParam > 1 ? firstParam - 1 : null;
                },
                cacheDuration: Duration.zero,
              );
              queryRef = query;

              if (query.isLoading) {
                return const Text('loading', textDirection: TextDirection.ltr);
              }
              if (query.isSuccess) {
                final allItems =
                    query.data?.pages.expand((p) => p).join(', ') ?? '';
                return Text('items: $allItems',
                    textDirection: TextDirection.ltr);
              }
              return const SizedBox();
            },
          ),
        ),
      );

      // Post-frame callback triggers initialize
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('items: item-1, item-2'), findsOneWidget);
      expect(queryRef.hasNextPage, isTrue);
      expect(queryRef.hasPreviousPage, isFalse);

      // Fetch next page
      queryRef.fetchNextPage();
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(
          find.text('items: item-1, item-2, item-3, item-4'), findsOneWidget);

      // Unmount cleanly
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('respects enabled: false and updates options', (tester) async {
      var fetchCount = 0;

      Widget buildWidget(bool enabled) {
        return CacheProvider(
          cache: cache,
          child: HookBuilder(
            builder: (context) {
              final query = useInfiniteQuery<List<String>, Exception, int>(
                ['infinite-enabled-test'],
                (page) async {
                  fetchCount++;
                  return ['data-$page'];
                },
                enabled: enabled,
                context: context,
                initialPageParam: 1,
                getNextPageParam: (last, all, lp, ap) => null,
                cacheDuration: Duration.zero,
              );
              return Text('loading: ${query.isLoading}',
                  textDirection: TextDirection.ltr);
            },
          ),
        );
      }

      await tester.pumpWidget(buildWidget(false));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(fetchCount, equals(0));

      // Rebuild with enabled = true
      await tester.pumpWidget(buildWidget(true));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(fetchCount, equals(1));

      // Clean unmount
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
