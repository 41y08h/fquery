import 'package:fquery_core/src/observer.dart';
import 'package:test/test.dart';

class TestObservable with Observable<String> {}

void main() {
  group('Observable mixin', () {
    test('subscribes and notifies global listener', () {
      final observable = TestObservable();
      var count = 0;

      observable.subscribe(1, () => count++);
      observable.notifyObservers();
      observable.notifyObservers();

      expect(count, equals(2));
    });

    test('unsubscribing removes global listener', () {
      final observable = TestObservable();
      var count = 0;

      observable.subscribe(1, () => count++);
      observable.notifyObservers();
      expect(count, equals(1));

      observable.unsubscribe(1);
      observable.notifyObservers();
      expect(count, equals(1));
    });

    test('scoped listeners receive only notifications for their scope', () {
      final observable = TestObservable();
      var countA = 0;
      var countB = 0;

      observable.subscribe(1, () => countA++, scope: 'scopeA');
      observable.subscribe(2, () => countB++, scope: 'scopeB');

      observable.notifyObservers(scope: 'scopeA');
      expect(countA, equals(1));
      expect(countB, equals(0));

      observable.notifyObservers(scope: 'scopeB');
      expect(countA, equals(1));
      expect(countB, equals(1));
    });

    test('unsubscribing scoped listener removes from that scope', () {
      final observable = TestObservable();
      var count = 0;

      observable.subscribe(1, () => count++, scope: 'scopeA');
      observable.notifyObservers(scope: 'scopeA');
      expect(count, equals(1));

      observable.unsubscribe(1, scope: 'scopeA');
      observable.notifyObservers(scope: 'scopeA');
      expect(count, equals(1));
    });

    test('subscribing with same id replaces the existing listener', () {
      final observable = TestObservable();
      var count1 = 0;
      var count2 = 0;

      observable.subscribe(1, () => count1++);
      observable.subscribe(1, () => count2++);

      observable.notifyObservers();
      expect(count1, equals(0));
      expect(count2, equals(1));
    });

    test('disposeSubscribers clears both global and scoped listeners', () {
      final observable = TestObservable();
      var countGlobal = 0;
      var countScoped = 0;

      observable.subscribe(1, () => countGlobal++);
      observable.subscribe(2, () => countScoped++, scope: 'scopeA');

      observable.disposeSubscribers();

      observable.notifyObservers();
      observable.notifyObservers(scope: 'scopeA');

      expect(countGlobal, equals(0));
      expect(countScoped, equals(0));
    });
  });
}
