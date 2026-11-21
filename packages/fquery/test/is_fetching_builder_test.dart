import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('IsFetchingBuilder', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('builds with current fetching count and updates on change',
        (tester) async {
      final completer = Completer<String>();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Column(
            textDirection: TextDirection.ltr,
            children: [
              IsFetchingBuilder(
                builder: (context, count) {
                  return Text('fetching: $count',
                      textDirection: TextDirection.ltr);
                },
              ),
              QueryBuilder<String, Exception>(
                options: QueryOptions<String, Exception>(
                  queryKey: QueryKey(['is-fetching-builder-test']),
                  queryFn: () => completer.future,
                  cacheDuration: Duration.zero,
                ),
                builder: (context, query) => const SizedBox(),
              ),
            ],
          ),
        ),
      );

      await tester.pump();
      expect(find.text('fetching: 1'), findsOneWidget);

      completer.complete('done');
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('fetching: 0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
