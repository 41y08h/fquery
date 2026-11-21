import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('useQueries', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('executes multiple queries and returns results',
        (tester) async {
      final completer1 = Completer<String>();
      final completer2 = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: HookBuilder(
            builder: (context) {
              final queries = useQueries<String, Exception>(
                [
                  QueryOptions<String, Exception>(
                    queryKey: QueryKey(['q1']),
                    queryFn: () => completer1.future,
                    cacheDuration: Duration.zero,
                  ),
                  QueryOptions<String, Exception>(
                    queryKey: QueryKey(['q2']),
                    queryFn: () => completer2.future,
                    cacheDuration: Duration.zero,
                  ),
                ],
                context: context,
              );

              return Column(
                textDirection: TextDirection.ltr,
                children: queries
                    .map((q) => Text(
                          q.isLoading ? 'loading' : 'data: ${q.data}',
                          textDirection: TextDirection.ltr,
                        ))
                    .toList(),
              );
            },
          ),
        ),
      );

      expect(find.text('loading'), findsNWidgets(2));

      completer1.complete('first');
      completer2.complete('second');
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('data: first'), findsOneWidget);
      expect(find.text('data: second'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('reconciles options when query list changes', (tester) async {
      Widget buildWidget(List<String> keys) {
        return CacheProvider(
          cache: cache,
          child: HookBuilder(
            builder: (context) {
              final queries = useQueries<String, Exception>(
                keys
                    .map(
                      (k) => QueryOptions<String, Exception>(
                        queryKey: QueryKey([k]),
                        queryFn: () async => 'val-$k',
                        cacheDuration: Duration.zero,
                      ),
                    )
                    .toList(),
                context: context,
              );

              return Column(
                textDirection: TextDirection.ltr,
                children: queries
                    .map((q) => Text(
                          '${q.data}',
                          textDirection: TextDirection.ltr,
                        ))
                    .toList(),
              );
            },
          ),
        );
      }

      await tester.pumpWidget(buildWidget(['a', 'b']));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('val-a'), findsOneWidget);
      expect(find.text('val-b'), findsOneWidget);

      // Rebuild with updated keys: remove 'a', keep 'b', add 'c'
      await tester.pumpWidget(buildWidget(['b', 'c']));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('val-b'), findsOneWidget);
      expect(find.text('val-c'), findsOneWidget);
      expect(find.text('val-a'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
