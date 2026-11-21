import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('MutationBuilder', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache();
    });

    testWidgets('transitions from idle to success and fires callbacks', (tester) async {
      final completer = Completer<String>();
      String? mutateParam;
      String? successData;
      bool settled = false;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: MutationBuilder<String, Exception, String, String>(
            (param) => completer.future,
            onMutate: (param) {
              mutateParam = param;
              return 'ctx-$param';
            },
            onSuccess: (data, param, ctx) {
              successData = data;
            },
            onSettled: (data, error, param, ctx) {
              settled = true;
            },
            builder: (context, mutation) {
              return Column(
                textDirection: TextDirection.ltr,
                children: [
                  Text('status: ${mutation.status}', textDirection: TextDirection.ltr),
                  Text('data: ${mutation.data}', textDirection: TextDirection.ltr),
                  GestureDetector(
                    onTap: () => mutation.mutate('param-value'),
                    child: const Text('trigger', textDirection: TextDirection.ltr),
                  ),
                ],
              );
            },
          ),
        ),
      );

      expect(find.text('status: MutationStatus.idle'), findsOneWidget);

      // Trigger mutation
      await tester.tap(find.text('trigger'));
      await tester.pump();

      expect(find.text('status: MutationStatus.pending'), findsOneWidget);
      expect(mutateParam, equals('param-value'));

      // Complete async mutation
      completer.complete('result-data');
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('status: MutationStatus.success'), findsOneWidget);
      expect(find.text('data: result-data'), findsOneWidget);
      expect(successData, equals('result-data'));
      expect(settled, isTrue);
    });

    testWidgets('transitions to error and fires onError callback on failure',
        (tester) async {
      Exception? caughtError;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: MutationBuilder<String, Exception, String, void>(
            (param) async => throw Exception('Mutation failed'),
            onError: (err, param, ctx) {
              caughtError = err;
            },
            builder: (context, mutation) {
              return Column(
                textDirection: TextDirection.ltr,
                children: [
                  Text('status: ${mutation.status}', textDirection: TextDirection.ltr),
                  Text('error: ${mutation.error}', textDirection: TextDirection.ltr),
                  GestureDetector(
                    onTap: () => mutation.mutate('error-param'),
                    child: const Text('trigger-fail', textDirection: TextDirection.ltr),
                  ),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('trigger-fail'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('status: MutationStatus.error'), findsOneWidget);
      expect(find.text('error: Exception: Mutation failed'), findsOneWidget);
      expect(caughtError, isNotNull);
    });

    testWidgets('updates observer options on didUpdateWidget', (tester) async {
      var callCount = 0;

      Widget buildWidget(void Function(String, String, void) onSuccess) {
        return CacheProvider(
          cache: cache,
          child: MutationBuilder<String, Exception, String, void>(
            (param) async => 'res-$param',
            onSuccess: onSuccess,
            builder: (context, mutation) {
              return GestureDetector(
                onTap: () => mutation.mutate('var'),
                child: Text('status: ${mutation.status}',
                    textDirection: TextDirection.ltr),
              );
            },
          ),
        );
      }

      await tester.pumpWidget(buildWidget((data, param, ctx) {
        callCount += 1;
      }));
      await tester.pump();

      // Update widget with new callback
      await tester.pumpWidget(buildWidget((data, param, ctx) {
        callCount += 10;
      }));
      await tester.pump();

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(callCount, equals(10));
    });
  });
}
