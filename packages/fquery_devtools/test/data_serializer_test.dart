import 'package:flutter_test/flutter_test.dart';
import 'package:fquery_core/fquery_core.dart';
import 'package:fquery_devtools/src/data_serializer.dart';

class _MapModel {
  final int id;
  final String name;
  _MapModel(this.id, this.name);

  Map<String, dynamic> toMap() => {'id': id, 'name': name};
}

class _JsonStringModel {
  final String title;
  _JsonStringModel(this.title);

  String toJson() => '{"title":"$title"}';
}

class _CustomPlainModel {
  final String label;
  _CustomPlainModel(this.label);
}

void main() {
  group('normalizeForInspection & formatInspectableText', () {
    test('normalizes primitives, maps, iterables, dates, durations, and enums', () {
      final result = normalizeForInspection({
        'count': 3,
        'active': true,
        'empty': null,
        'status': QueryStatus.success,
        'time': DateTime.utc(2026, 1, 2, 3, 4, 5),
        'delay': const Duration(seconds: 2),
        'items': ['a', 'b'],
      }) as Map<String, Object?>;

      expect(result['count'], equals(3));
      expect(result['active'], isTrue);
      expect(result['empty'], isNull);
      expect(result['status'], equals('success'));
      expect(result['time'], equals('2026-01-02T03:04:05.000Z'));
      expect(result['delay'], equals('0:00:02.000000'));
      expect(result['items'], equals(['a', 'b']));
    });

    test('normalizes InfiniteQueryData and FetchMeta', () {
      final result = normalizeForInspection({
        'infinite': InfiniteQueryData<String, int>(
          pages: ['p1', 'p2'],
          pageParams: [1, 2],
        ),
        'meta': FetchMeta(direction: FetchDirection.forward),
      }) as Map<String, Object?>;

      expect(
        result['infinite'],
        equals({
          'pages': ['p1', 'p2'],
          'pageParams': [1, 2],
        }),
      );
      expect(result['meta'], equals({'direction': 'forward'}));
    });

    test('supports toMap, JSON-string toJson, custom serializer, and cycle safety', () {
      final cyclic = <String, Object?>{};
      cyclic['self'] = cyclic;

      final normalized = normalizeForInspection(
        {
          'mapModel': _MapModel(7, 'Ada'),
          'jsonModel': _JsonStringModel('Hello'),
          'customModel': _CustomPlainModel('Custom'),
          'cyclic': cyclic,
        },
        serializer: (value) {
          if (value is _CustomPlainModel) {
            return {'label': value.label};
          }
          return value;
        },
      ) as Map<String, Object?>;

      expect(normalized['mapModel'], equals({'id': 7, 'name': 'Ada'}));
      expect(normalized['jsonModel'], equals({'title': 'Hello'}));
      expect(normalized['customModel'], equals({'label': 'Custom'}));
      expect(
        (normalized['cyclic'] as Map)['self'].toString(),
        contains('<circular'),
      );

      final pretty = formatInspectableText(_MapModel(1, 'Test'));
      expect(pretty, contains('"id": 1'));
      expect(pretty, contains('"name": "Test"'));
    });
  });
}
