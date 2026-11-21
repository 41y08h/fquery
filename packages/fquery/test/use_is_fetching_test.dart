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
  });
}
