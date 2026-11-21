import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
  group('Mutations', () {
    test('Mutation transitions from idle to success', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        expect(observer.mutation.isIdle, isTrue);
        expect(observer.mutation.data, isNull);

        observer.mutate(42);
        async.flushMicrotasks();

        expect(observer.mutation.isSuccess, isTrue);
        expect(observer.mutation.data, equals('result_42'));
        expect(observer.mutation.error, isNull);
      });
    });

    test('Mutation transitions from idle to error', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => throw Exception('failed'),
          ),
        );

        observer.mutate(42);
        async.flushMicrotasks();

        expect(observer.mutation.isError, isTrue);
        expect(observer.mutation.error, isA<Exception>());
        expect(observer.mutation.data, isNull);
      });
    });

    test('Concurrent mutation is rejected', () {
      fakeAsync((async) {
        var callCount = 0;
        final completer = Completer<String>();

        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) {
              callCount++;
              return completer.future;
            },
          ),
        );

        observer.mutate(1);
        observer.mutate(2);

        completer.complete('done');
        async.flushMicrotasks();

        expect(callCount, equals(1));
      });
    });

    test('Lifecycle callbacks fire in order with context on success', () {
      fakeAsync((async) {
        final calls = <String>[];

        final observer = MutationObserver<String, Exception, int, String>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
            onMutate: (int x) {
              calls.add('onMutate');
              return 'ctx_$x';
            },
            onSuccess: (data, vars, ctx) => calls.add('onSuccess:$ctx'),
            onError: (err, vars, ctx) => calls.add('onError:$ctx'),
            onSettled: (data, err, vars, ctx) => calls.add('onSettled:$ctx'),
          ),
        );

        observer.mutate(5);
        async.flushMicrotasks();

        expect(
            calls, equals(['onMutate', 'onSuccess:ctx_5', 'onSettled:ctx_5']));
      });
    });

    test('Lifecycle callbacks fire in order with context on error', () {
      fakeAsync((async) {
        final calls = <String>[];

        final observer = MutationObserver<String, Exception, int, String>(
          options: MutationOptions(
            mutationFn: (int x) async => throw Exception('fail'),
            onMutate: (int x) {
              calls.add('onMutate');
              return 'ctx_$x';
            },
            onSuccess: (data, vars, ctx) => calls.add('onSuccess:$ctx'),
            onError: (err, vars, ctx) => calls.add('onError:$ctx'),
            onSettled: (data, err, vars, ctx) => calls.add('onSettled:$ctx'),
          ),
        );

        observer.mutate(5);
        async.flushMicrotasks();

        expect(
            calls, equals(['onMutate', 'onError:ctx_5', 'onSettled:ctx_5']));
      });
    });

    test('mutateAsync returns data on success', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        String? result;
        observer.mutateAsync(42).then((data) => result = data);
        async.flushMicrotasks();

        expect(result, equals('result_42'));
      });
    });

    test('mutateAsync throws on error', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => throw Exception('fail'),
          ),
        );

        Object? caught;
        observer.mutateAsync(42).catchError((e) {
          caught = e;
          return null;
        });
        async.flushMicrotasks();

        expect(caught, isA<Exception>());
        expect(observer.mutation.isError, isTrue);
      });
    });

    test('reset() returns mutation to idle state', () {
      fakeAsync((async) {
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        observer.mutate(1);
        async.flushMicrotasks();
        expect(observer.mutation.isSuccess, isTrue);

        observer.reset();

        expect(observer.mutation.isIdle, isTrue);
        expect(observer.mutation.data, isNull);
        expect(observer.mutation.error, isNull);
        expect(observer.mutation.submittedAt, isNull);
      });
    });

    test('submittedAt is set on mutate', () {
      fakeAsync((async) {
        var now = clock.now();
        withClock(Clock(() => now), () {
          final observer = MutationObserver<String, Exception, int, void>(
            options: MutationOptions(
              mutationFn: (int x) async => 'result_$x',
            ),
          );

          observer.mutate(1);
          expect(observer.mutation.submittedAt, equals(now));

          async.flushMicrotasks();
        });
      });
    });

    test('Mutation notifies subscribers on state changes', () {
      fakeAsync((async) {
        var notificationCount = 0;
        final observer = MutationObserver<String, Exception, int, void>(
          options: MutationOptions(
            mutationFn: (int x) async => 'result_$x',
          ),
        );

        observer.subscribe(1, () => notificationCount++);

        observer.mutate(1);
        async.flushMicrotasks();

        // onMutationUpdated + dispatch(mutate) + dispatch(success) = 3
        expect(notificationCount, equals(3));
      });
    });

    test(
        'transitions to error on unexpected exception and allows subsequent mutations',
        () {
      fakeAsync((async) {
        var callCount = 0;
        final observer = MutationObserver<String, FormatException, int, void>(
          options: MutationOptions(
            mutationFn: (x) {
              callCount++;
              if (callCount == 1) {
                // Throws an unexpected exception that is NOT FormatException
                throw RangeError('index out of bounds');
              }
              return Future.value('success_$x');
            },
          ),
        );

        // First mutate throws unexpected non-TError
        observer.mutate(1);
        async.flushMicrotasks();

        expect(observer.mutation.isError, isTrue);
        expect(observer.mutation.isPending, isFalse);

        // Second mutate must NOT be rejected
        observer.mutate(2);
        async.flushMicrotasks();

        expect(observer.mutation.isSuccess, isTrue);
        expect(observer.mutation.data, equals('success_2'));
        expect(callCount, equals(2));
      });
    });

    test(
        'transitions to error and clears isPending when onMutate throws in mutate',
        () {
      fakeAsync((async) {
        var callCount = 0;
        final observer = MutationObserver<String, Exception, int, String>(
          options: MutationOptions(
            mutationFn: (x) {
              callCount++;
              return Future.value('success_$x');
            },
            onMutate: (x) {
              if (x == 1) {
                throw Exception('onMutate failed');
              }
              return 'ctx_$x';
            },
          ),
        );

        // mutate with x == 1 where onMutate throws
        observer.mutate(1);
        async.flushMicrotasks();

        expect(observer.mutation.isError, isTrue);
        expect(observer.mutation.isPending, isFalse);
        expect(callCount, equals(0)); // mutationFn must not have run

        // Subsequent mutate must succeed and not be frozen
        observer.mutate(2);
        async.flushMicrotasks();

        expect(observer.mutation.isSuccess, isTrue);
        expect(observer.mutation.data, equals('success_2'));
        expect(callCount, equals(1));
      });
    });

    test(
        'transitions to error and rethrows when onMutate throws in mutateAsync',
        () async {
      var callCount = 0;
      final observer = MutationObserver<String, Exception, int, String>(
        options: MutationOptions(
          mutationFn: (x) {
            callCount++;
            return Future.value('success_$x');
          },
          onMutate: (x) {
            if (x == 1) {
              throw Exception('onMutate async failed');
            }
            return 'ctx_$x';
          },
        ),
      );

      // mutateAsync with x == 1 must rethrow
      expect(
        () => observer.mutateAsync(1),
        throwsA(isA<Exception>()),
      );

      expect(observer.mutation.isError, isTrue);
      expect(observer.mutation.isPending, isFalse);
      expect(callCount, equals(0));

      // Subsequent mutateAsync must succeed
      final result = await observer.mutateAsync(2);
      expect(result, equals('success_2'));
      expect(observer.mutation.isSuccess, isTrue);
      expect(callCount, equals(1));
    });
  });
}
