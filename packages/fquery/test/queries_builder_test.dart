import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('QueriesBuilder', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('executes queries and rebuilds on resolution', (tester) async {
      final completer1 = Completer<String>();
      final completer2 = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: QueriesBuilder<String, Exception>(
            options: [
              QueryOptions<String, Exception>(
                queryKey: QueryKey(['qb-1']),
                queryFn: () => completer1.future,
                cacheDuration: Duration.zero,
              ),
              QueryOptions<String, Exception>(
                queryKey: QueryKey(['qb-2']),
                queryFn: () => completer2.future,
                cacheDuration: Duration.zero,
              ),
            ],
            builder: (context, queries) {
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

    testWidgets(
        'updates observers when widget options change via didUpdateWidget',
        (tester) async {
      Widget buildWidget(List<String> keys) {
        return CacheProvider(
          cache: cache,
          child: QueriesBuilder<String, Exception>(
            options: keys
                .map((k) => QueryOptions<String, Exception>(
                      queryKey: QueryKey([k]),
                      queryFn: () async => 'val-$k',
                      cacheDuration: Duration.zero,
                    ))
                .toList(),
            builder: (context, queries) {
              return Column(
                textDirection: TextDirection.ltr,
                children: queries
                    .map((q) =>
                        Text('${q.data}', textDirection: TextDirection.ltr))
                    .toList(),
              );
            },
          ),
        );
      }

      await tester.pumpWidget(buildWidget(['x', 'y']));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('val-x'), findsOneWidget);
      expect(find.text('val-y'), findsOneWidget);

      // Update options
      await tester.pumpWidget(buildWidget(['y', 'z']));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('val-y'), findsOneWidget);
      expect(find.text('val-z'), findsOneWidget);
      expect(find.text('val-x'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
        'safely notifies IsFetchingBuilder when a fetching query is removed on didUpdateWidget',
        (tester) async {
      final c1 = Completer<String>();
      final c2 = Completer<String>();

      Widget buildWidget(bool includeSecond) {
        return CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              IsFetchingBuilder(
                builder: (context, count) =>
                    Text('fetching: $count', textDirection: TextDirection.ltr),
              ),
              QueriesBuilder<String, Exception>(
                options: [
                  QueryOptions<String, Exception>(
                    queryKey: QueryKey(['q-keep']),
                    queryFn: () => c1.future,
                  ),
                  if (includeSecond)
                    QueryOptions<String, Exception>(
                      queryKey: QueryKey(['q-drop']),
                      queryFn: () => c2.future,
                    ),
                ],
                builder: (context, queries) => Text(
                  'len: ${queries.length}',
                  textDirection: TextDirection.ltr,
                ),
              ),
            ],
          ),
        );
      }

      await tester.pumpWidget(buildWidget(true));
      await tester.pump();
      expect(find.text('fetching: 2'), findsOneWidget);

      await tester.pumpWidget(buildWidget(false));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('fetching: 1'), findsOneWidget);
      expect(find.text('len: 1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
