import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:fquery_core/src/retry_resolver.dart';
import 'package:test/test.dart';

void main() {
  group('RetryResolver', () {
    test('resolves successfully on first attempt', () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        var resolvedValue = '';
        var errorCalled = false;
        var cancelCalled = false;

        resolver.resolve<String, Exception>(
          () => 'hello',
          retryCount: 3,
          retryDelay: const Duration(milliseconds: 100),
          onResolve: (val) => resolvedValue = val,
          onError: (_) => errorCalled = true,
          onCancel: () => cancelCalled = true,
        );

        async.flushMicrotasks();

        expect(resolvedValue, equals('hello'));
        expect(errorCalled, isFalse);
        expect(cancelCalled, isFalse);
      });
    });

    test('retries on failure and resolves when attempt succeeds', () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        var attempts = 0;
        var resolvedValue = '';
        var errorCalled = false;

        resolver.resolve<String, Exception>(
          () {
            attempts++;
            if (attempts < 3) {
              throw Exception('temporary failure');
            }
            return 'success_on_attempt_3';
          },
          retryCount: 3,
          retryDelay: const Duration(milliseconds: 50),
          onResolve: (val) => resolvedValue = val,
          onError: (_) => errorCalled = true,
          onCancel: () {},
        );

        // Attempt 1 fails
        async.flushMicrotasks();
        expect(attempts, equals(1));
        expect(resolvedValue, isEmpty);

        // Advance past retry delay 1 -> Attempt 2 fails
        async.elapse(const Duration(milliseconds: 50));
        expect(attempts, equals(2));
        expect(resolvedValue, isEmpty);

        // Advance past retry delay 2 -> Attempt 3 succeeds
        async.elapse(const Duration(milliseconds: 50));
        expect(attempts, equals(3));
        expect(resolvedValue, equals('success_on_attempt_3'));
        expect(errorCalled, isFalse);
      });
    });

    test('calls onError when all retry attempts are exhausted', () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        var attempts = 0;
        dynamic caughtError;
        var resolveCalled = false;

        resolver.resolve<String, Exception>(
          () {
            attempts++;
            throw Exception('permanent failure');
          },
          retryCount: 2,
          retryDelay: const Duration(milliseconds: 50),
          onResolve: (_) => resolveCalled = true,
          onError: (err) => caughtError = err,
          onCancel: () {},
        );

        // Max attempts = 2 retries + 1 initial = 3
        async.elapse(const Duration(milliseconds: 200));

        expect(attempts, equals(3));
        expect(caughtError, isA<Exception>());
        expect(resolveCalled, isFalse);
      });
    });

    test('cancel() stops retries and invokes onCancel', () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        var attempts = 0;
        var cancelCalled = false;
        var errorCalled = false;

        resolver.resolve<String, Exception>(
          () {
            attempts++;
            throw Exception('error');
          },
          retryCount: 5,
          retryDelay: const Duration(milliseconds: 100),
          onResolve: (_) {},
          onError: (_) => errorCalled = true,
          onCancel: () => cancelCalled = true,
        );

        // Initial attempt runs and fails
        async.flushMicrotasks();
        expect(attempts, equals(1));

        // Cancel during the delay before attempt 2
        resolver.cancel();
        expect(cancelCalled, isTrue);

        // Advance time - no further attempts should run
        async.elapse(const Duration(milliseconds: 500));
        expect(attempts, equals(1));
        expect(errorCalled, isFalse);
      });
    });

    test('prevents concurrent resolutions while running', () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        final completer = Completer<String>();
        var firstResolved = '';
        var secondResolved = '';

        resolver.resolve<String, Exception>(
          () => completer.future,
          retryCount: 0,
          retryDelay: Duration.zero,
          onResolve: (val) => firstResolved = val,
          onError: (_) {},
          onCancel: () {},
        );

        // Second call while first is in flight
        resolver.resolve<String, Exception>(
          () async => 'second',
          retryCount: 0,
          retryDelay: Duration.zero,
          onResolve: (val) => secondResolved = val,
          onError: (_) {},
          onCancel: () {},
        );

        completer.complete('first');
        async.flushMicrotasks();

        expect(firstResolved, equals('first'));
        expect(secondResolved, isEmpty);
      });
    });

    test(
        'resets _isRunning even when unexpected non-TError exception is thrown',
        () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        dynamic firstError;
        var secondResolved = '';

        // Call with a non-TError exception (e.g. FormatException when TError is FormatException-incompatible or specific)
        resolver.resolve<String, FormatException>(
          () => throw StateError('unexpected state error'),
          retryCount: 2,
          retryDelay: Duration.zero,
          onResolve: (_) {},
          onError: (err) => firstError = err,
          onCancel: () {},
        );

        async.flushMicrotasks();
        expect(firstError, isA<StateError>());

        // Subsequent call must NOT be locked out
        resolver.resolve<String, Exception>(
          () => 'recovered',
          retryCount: 0,
          retryDelay: Duration.zero,
          onResolve: (val) => secondResolved = val,
          onError: (_) {},
          onCancel: () {},
        );

        async.flushMicrotasks();
        expect(secondResolved, equals('recovered'));
      });
    });

    test('cancel() on idle resolver does not invoke stale onCancel', () async {
      final resolver = RetryResolver();
      var cancelCount = 0;

      await resolver.resolve<String, Exception>(
        () => 'done',
        retryCount: 0,
        retryDelay: Duration.zero,
        onResolve: (_) {},
        onError: (_) {},
        onCancel: () => cancelCount++,
      );

      // Calling cancel while idle must be a no-op
      resolver.cancel();
      expect(cancelCount, equals(0));
    });

    test('rejected concurrent resolution does not overwrite active onCancel', () {
      fakeAsync((async) {
        final resolver = RetryResolver();
        final completer = Completer<String>();
        var firstCancelCount = 0;
        var secondCancelCount = 0;

        // First resolution starts and remains in-flight
        resolver.resolve<String, Exception>(
          () => completer.future,
          retryCount: 0,
          retryDelay: Duration.zero,
          onResolve: (_) {},
          onError: (_) {},
          onCancel: () => firstCancelCount++,
        );

        // Second resolution arrives and is rejected because first is running
        resolver.resolve<String, Exception>(
          () => completer.future,
          retryCount: 0,
          retryDelay: Duration.zero,
          onResolve: (_) {},
          onError: (_) {},
          onCancel: () => secondCancelCount++,
        );

        // Cancelling the active resolution must invoke first caller's onCancel, not second
        resolver.cancel();

        expect(firstCancelCount, equals(1));
        expect(secondCancelCount, equals(0));
      });
    });
  });
}
