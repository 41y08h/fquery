import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';

void main() {
  group('CacheProvider', () {
    testWidgets('provides QueryCache down the widget tree', (tester) async {
      final cache = QueryCache();
      QueryCache? retrievedCache;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: Builder(
            builder: (context) {
              retrievedCache = CacheProvider.get(context);
              return const SizedBox();
            },
          ),
        ),
      );

      expect(retrievedCache, isNotNull);
      expect(identical(retrievedCache, cache), isTrue);
    });

    testWidgets('throws assertion error when accessed without CacheProvider ancestor',
        (tester) async {
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            expect(
              () => CacheProvider.get(context),
              throwsA(isA<AssertionError>()),
            );
            return const SizedBox();
          },
        ),
      );
    });
  });
}
