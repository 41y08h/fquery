import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('useIsFetching', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('reacts to active fetches count', (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              HookBuilder(
                builder: (context) {
                  final count = useIsFetching(context);
                  return Text('fetching: $count',
                      textDirection: TextDirection.ltr);
                },
              ),
              HookBuilder(
                builder: (context) {
                  useQuery<String, Exception>(
                    ['fetching-hook-key'],
                    () => completer.future,
                    cacheDuration: Duration.zero,
                    context: context,
                  );
                  return const SizedBox();
                },
              ),
            ],
          ),
        ),
      );

      // Query starts fetching
      await tester.pump();
      expect(find.text('fetching: 1'), findsOneWidget);

      // Complete fetch
      completer.complete('data');
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('fetching: 0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
        'does not throw when useQuery unmounts while fetching alongside IsFetchingBuilder',
        (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              IsFetchingBuilder(
                builder: (context, count) =>
                    Text('fetching: $count', textDirection: TextDirection.ltr),
              ),
              HookBuilder(
                builder: (context) {
                  useQuery<String, Exception>(
                    ['unmount-while-fetching'],
                    () => completer.future,
                    context: context,
                  );
                  return const SizedBox();
                },
              ),
            ],
          ),
        ),
      );

      await tester.pump();
      expect(find.text('fetching: 1'), findsOneWidget);

      // Unmount only useQuery during build/finalizeTree while IsFetchingBuilder stays mounted
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              IsFetchingBuilder(
                builder: (context, count) =>
                    Text('fetching: $count', textDirection: TextDirection.ltr),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('fetching: 0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
        'safely notifies IsFetchingBuilder when sibling QueryBuilder starts fetching during build',
        (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              // Built BEFORE QueryBuilder so QueryBuilder.didChangeDependencies
              // triggers a synchronous cache notification while building.
              IsFetchingBuilder(
                builder: (context, count) =>
                    Text('fetching: $count', textDirection: TextDirection.ltr),
              ),
              QueryBuilder<String, Exception>(
                options: QueryOptions(
                  queryKey: QueryKey(['sync-build-notify']),
                  queryFn: () => completer.future,
                ),
                builder: (context, query) => const SizedBox(),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('fetching: 1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('handles Navigator push and pop while useQuery is fetching',
        (tester) async {
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: WidgetsApp(
            color: const Color(0xFFFFFFFF),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: Column(
              textDirection: TextDirection.ltr,
              children: [
                IsFetchingBuilder(
                  builder: (context, count) =>
                      Text('nav-fetching: $count', textDirection: TextDirection.ltr),
                ),
                Builder(
                  builder: (context) => GestureDetector(
                    onTap: () {
                      Navigator.of(context).push(
                        PageRouteBuilder<void>(
                          pageBuilder: (_, __, ___) => HookBuilder(
                            builder: (ctx) {
                              useQuery<String, Exception>(
                                ['nav-pop-while-fetching'],
                                () => Completer<String>().future,
                                context: ctx,
                              );
                              return GestureDetector(
                                onTap: () => Navigator.of(ctx).pop(),
                                child: const Text('Pop',
                                    textDirection: TextDirection.ltr),
                              );
                            },
                          ),
                        ),
                      );
                    },
                    child: const Text('Push', textDirection: TextDirection.ltr),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('nav-fetching: 0'), findsOneWidget);

      await tester.tap(find.text('Push'));
      await tester.pumpAndSettle();
      expect(cache.isFetching, 1);

      await tester.tap(find.text('Pop'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(cache.isFetching, 0);
      expect(find.text('nav-fetching: 0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
