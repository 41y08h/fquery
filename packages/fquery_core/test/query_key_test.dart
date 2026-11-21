import 'package:fquery_core/fquery_core.dart';
import 'package:test/test.dart';

void main() {
  group('QueryKey', () {
    test('deep equality on identical nested lists and primitives', () {
      final key1 = QueryKey(['todos', 1, 'comments']);
      final key2 = QueryKey(['todos', 1, 'comments']);

      expect(key1, equals(key2));
      expect(key1.hashCode, equals(key2.hashCode));
    });

    test('deep equality on nested maps', () {
      final key1 = QueryKey([
        'users',
        {'filter': 'active', 'page': 1}
      ]);
      final key2 = QueryKey([
        'users',
        {'filter': 'active', 'page': 1}
      ]);

      expect(key1, equals(key2));
      expect(key1.hashCode, equals(key2.hashCode));
    });

    test('inequality when elements or order differ', () {
      final key1 = QueryKey(['a', 'b']);
      final key2 = QueryKey(['b', 'a']);
      final key3 = QueryKey(['a', 'b', 'c']);

      expect(key1, isNot(equals(key2)));
      expect(key1, isNot(equals(key3)));
    });

    test('serialized property produces valid JSON representation', () {
      final key = QueryKey([
        'items',
        {'id': 42}
      ]);

      expect(key.serialized, equals('["items",{"id":42}]'));
      expect(key.toString(), equals('QueryKey(["items",{"id":42}])'));
    });
  });
}
