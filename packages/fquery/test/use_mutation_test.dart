import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/devtools.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('useMutation', () {
    testWidgets('transitions from idle to success and fires callbacks',
        (tester) async {
      final completer = Completer<String>();
      String? mutateParam;
      String? successData;
      bool settled = false;
      late MutationResult<String, Exception, String> mutationRef;

      await tester.pumpWidget(
        HookBuilder(
          builder: (context) {
            final mutation = useMutation<String, Exception, String, String>(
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
            );
            mutationRef = mutation;

            return Column(
              textDirection: TextDirection.ltr,
              children: [
                Text('status: ${mutation.status}',
                    textDirection: TextDirection.ltr),
                Text('data: ${mutation.data}',
                    textDirection: TextDirection.ltr),
                GestureDetector(
                  onTap: () => mutation.mutate('var-1'),
                  child:
                      const Text('trigger', textDirection: TextDirection.ltr),
                ),
              ],
            );
          },
        ),
      );

      expect(find.text('status: MutationStatus.idle'), findsOneWidget);
      expect(mutationRef.variables, isNull);

      // Trigger mutation
      await tester.tap(find.text('trigger'));
      await tester.pump();

      expect(find.text('status: MutationStatus.pending'), findsOneWidget);
      expect(mutateParam, equals('var-1'));
      expect(mutationRef.variables, equals('var-1'));

      // Complete mutation
      completer.complete('done');
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(find.text('status: MutationStatus.success'), findsOneWidget);
      expect(find.text('data: done'), findsOneWidget);
      expect(successData, equals('done'));
      expect(settled, isTrue);

      // Test reset
      mutationRef.reset();
      await tester.pump();

      expect(find.text('status: MutationStatus.idle'), findsOneWidget);
      expect(mutationRef.data, isNull);
    });

    testWidgets('handles error and mutateAsync throws on failure',
        (tester) async {
      Exception? caughtError;
      late MutationResult<String, Exception, String> mutationRef;

      await tester.pumpWidget(
        HookBuilder(
          builder: (context) {
            final mutation = useMutation<String, Exception, String, void>(
              (param) async => throw Exception('mutation failed'),
              onError: (error, param, ctx) {
                caughtError = error;
              },
            );
            mutationRef = mutation;

            return Text('status: ${mutation.status}',
                textDirection: TextDirection.ltr);
          },
        ),
      );

      expect(find.text('status: MutationStatus.idle'), findsOneWidget);

      expect(
        () async => await mutationRef.mutateAsync('err-var'),
        throwsA(isA<Exception>()),
      );
      await tester.pump();

      expect(find.text('status: MutationStatus.error'), findsOneWidget);
      expect(caughtError, isNotNull);
      expect(caughtError.toString(), contains('mutation failed'));
    });

    testWidgets('updates options when widget rebuilds with new callback',
        (tester) async {
      var callCounter = 0;

      Widget buildWidget(void Function(String, String, void) onSuccess) {
        return HookBuilder(
          builder: (context) {
            final mutation = useMutation<String, Exception, String, void>(
              (param) async => 'ok-$param',
              onSuccess: onSuccess,
            );

            return GestureDetector(
              onTap: () => mutation.mutate('test'),
              child: Text('status: ${mutation.status}',
                  textDirection: TextDirection.ltr),
            );
          },
        );
      }

      await tester.pumpWidget(buildWidget((data, param, ctx) {
        callCounter += 1;
      }));
      await tester.pump();

      // Update widget with new callback
      await tester.pumpWidget(buildWidget((data, param, ctx) {
        callCounter += 10;
      }));
      await tester.pump();

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(callCounter, equals(10));
    });

    testWidgets(
      'works without CacheProvider and tracks in QueryCache when provided',
      (tester) async {
        late MutationResult<String, Exception, String> unattached;
        await tester.pumpWidget(
          HookBuilder(
            builder: (context) {
              unattached = useMutation<String, Exception, String, void>(
                (value) async => 'plain:$value',
              );
              return const SizedBox.shrink();
            },
          ),
        );

        final plainResult = await unattached.mutateAsync('x');
        expect(plainResult, equals('plain:x'));

        final cache = QueryCache();
        late MutationResult<String, Exception, String> attached;

        await tester.pumpWidget(
          CacheProvider(
            cache: cache,
            child: HookBuilder(
              builder: (context) {
                attached = useMutation<String, Exception, String, void>(
                  (value) async => 'tracked:$value',
                  debugLabel: 'createItem',
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(cache.mutations, isEmpty);

        attached.mutate('alpha');
        await tester.pump();
        await tester.pump(Duration.zero);

        expect(cache.mutations.length, equals(1));
        expect(cache.mutations.single.label, equals('createItem'));
        expect(cache.mutations.single.isActive, isTrue);
        expect(cache.mutations.single.status, equals(MutationStatus.success));
        expect(cache.mutations.single.variables, equals('alpha'));
        expect(cache.mutations.single.data, equals('tracked:alpha'));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        expect(cache.mutations.single.isActive, isFalse);
      },
    );
  });
}
