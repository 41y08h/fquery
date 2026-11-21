import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('useQuery', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('fetches, resolves data, and rebuilds HookWidget', (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: HookBuilder(
            builder: (context) {
              final query = useQuery<String, Exception>(
                ['hook-test'],
                () => completer.future,
                cacheDuration: Duration.zero,
                context: context,
              );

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

      completer.complete('hook-resolved');
      await tester.pump();

      expect(find.text('loading'), findsNothing);
      expect(find.text('data: hook-resolved'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('multiple widgets sharing same query key deduplicate in-flight fetch',
        (tester) async {
      var fetchCount = 0;
      final completer = Completer<String>();

      Future<String> fetchFn() {
        fetchCount++;
        return completer.future;
      }

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              HookBuilder(
                builder: (context) {
                  final q1 = useQuery<String, Exception>(
                    ['shared-key'],
                    fetchFn,
                    cacheDuration: Duration.zero,
                    context: context,
                  );
                  return Text('w1: ${q1.data}', textDirection: TextDirection.ltr);
                },
              ),
              HookBuilder(
                builder: (context) {
                  final q2 = useQuery<String, Exception>(
                    ['shared-key'],
                    fetchFn,
                    cacheDuration: Duration.zero,
                    context: context,
                  );
                  return Text('w2: ${q2.data}', textDirection: TextDirection.ltr);
                },
              ),
            ],
          ),
        ),
      );

      // Only one fetch should have been initiated
      expect(fetchCount, equals(1));

      completer.complete('shared-result');
      await tester.pump();

      expect(find.text('w1: shared-result'), findsOneWidget);
      expect(find.text('w2: shared-result'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('does not fetch when enabled is false', (tester) async {
      var fetchCalled = false;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: HookBuilder(
            builder: (context) {
              final query = useQuery<String, Exception>(
                ['disabled-hook'],
                () async {
                  fetchCalled = true;
                  return 'data';
                },
                enabled: false,
                cacheDuration: Duration.zero,
                context: context,
              );
              return Text('isFetching: ${query.isFetching}', textDirection: TextDirection.ltr);
            },
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));
      expect(fetchCalled, isFalse);
      expect(find.text('isFetching: false'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
