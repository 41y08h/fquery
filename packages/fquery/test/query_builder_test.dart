import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('QueryBuilder', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('renders loading state initially, then success state on resolution',
        (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: QueryBuilder<String, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['test-loading-success']),
              queryFn: () => completer.future,
              cacheDuration: Duration.zero,
            ),
            builder: (context, query) {
              if (query.isLoading) {
                return const Text('loading', textDirection: TextDirection.ltr);
              }
              if (query.isSuccess) {
                return Text('data: ${query.data}', textDirection: TextDirection.ltr);
              }
              return const SizedBox();
            },
          ),
        ),
      );

      expect(find.text('loading'), findsOneWidget);
      expect(find.text('data: hello world'), findsNothing);

      completer.complete('hello world');
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('loading'), findsNothing);
      expect(find.text('data: hello world'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('renders error state when queryFn throws', (tester) async {
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: QueryBuilder<String, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['test-error']),
              queryFn: () async => throw Exception('Fetch failed'),
              retryCount: 0,
              cacheDuration: Duration.zero,
            ),
            builder: (context, query) {
              if (query.isLoading) {
                return const Text('loading', textDirection: TextDirection.ltr);
              }
              if (query.isError) {
                return Text('error: ${query.error}', textDirection: TextDirection.ltr);
              }
              return const SizedBox();
            },
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('error: Exception: Fetch failed'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('rebuilds reactively when cache is manually updated via setQueryData',
        (tester) async {
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: QueryBuilder<String, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['test-set-data']),
              queryFn: () async => 'initial',
              cacheDuration: Duration.zero,
            ),
            builder: (context, query) {
              if (query.isSuccess) {
                return Text('value: ${query.data}', textDirection: TextDirection.ltr);
              }
              return const Text('waiting', textDirection: TextDirection.ltr);
            },
          ),
        ),
      );

      await tester.pump();
      expect(find.text('value: initial'), findsOneWidget);

      cache.setQueryData<String, Exception>(['test-set-data'], (_) => 'updated-manually');
      await tester.pump();

      expect(find.text('value: updated-manually'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('does not fetch when enabled is false', (tester) async {
      var fetchCalled = false;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: QueryBuilder<String, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['test-disabled']),
              queryFn: () async {
                fetchCalled = true;
                return 'data';
              },
              enabled: false,
              cacheDuration: Duration.zero,
            ),
            builder: (context, query) {
              return Text('fetching: ${query.isFetching}', textDirection: TextDirection.ltr);
            },
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));
      expect(fetchCalled, isFalse);
      expect(find.text('fetching: false'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('disposes observer and cleans up cache when unmounted from tree',
        (tester) async {
      final key = QueryKey<String, Exception>(['test-unmount']);

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: QueryBuilder<String, Exception>(
            options: QueryOptions(
              queryKey: key,
              queryFn: () async => 'unmount-data',
              cacheDuration: Duration.zero,
            ),
            builder: (context, query) => const SizedBox(),
          ),
        ),
      );

      await tester.pump();
      expect(cache.queries.containsKey(key), isTrue);

      // Unmount QueryBuilder
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: const SizedBox(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(cache.queries.containsKey(key), isFalse);
    });

    testWidgets(
        'does not throw when a fetching QueryBuilder unmounts alongside another shared QueryBuilder',
        (tester) async {
      final key = QueryKey<String, Exception>(['shared-unmount']);

      Widget buildTree({required bool includeFirst}) {
        return CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              if (includeFirst)
                KeyedSubtree(
                  key: const ValueKey('first'),
                  child: QueryBuilder<String, Exception>(
                    options: QueryOptions(
                      queryKey: key,
                      queryFn: () async {
                        await Future.delayed(const Duration(milliseconds: 80));
                        return 'done';
                      },
                    ),
                    builder: (context, query) => Text(
                      'first: ${query.isFetching}',
                      textDirection: TextDirection.ltr,
                    ),
                  ),
                ),
              KeyedSubtree(
                key: const ValueKey('second'),
                child: QueryBuilder<String, Exception>(
                  options: QueryOptions(
                    queryKey: key,
                    queryFn: () async {
                      await Future.delayed(const Duration(milliseconds: 80));
                      return 'done';
                    },
                  ),
                  builder: (context, query) => Text(
                    'second: ${query.isFetching}',
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      await tester.pumpWidget(buildTree(includeFirst: true));
      expect(cache.isFetching, 1);
      expect(find.text('second: true'), findsOneWidget);

      // Unmount the first QueryBuilder (which owns the active resolver)
      await tester.pumpWidget(buildTree(includeFirst: false));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('second: false'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });
}
