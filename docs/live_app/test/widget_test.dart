import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_devtools/fquery_devtools.dart';
import 'package:fquery_live_demos/main.dart';

void main() {
  Future<void> pumpRoute(
    WidgetTester tester,
    String route,
    Future<void> Function(QueryCache cache) body,
  ) async {
    final cache = QueryCache(
      defaultQueryOptions: DefaultQueryOptions(
        staleDuration: const Duration(seconds: 6),
        cacheDuration: const Duration(minutes: 5),
      ),
    );
    await tester.pumpWidget(
      FqueryLiveDemoApp(cache: cache, initialRoute: route),
    );
    try {
      await body(cache);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      cache.removeQueries<dynamic, Exception>([]);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('Stale demo mounts, unmounts cleanly, and opens DevTools', (
    tester,
  ) async {
    await pumpRoute(tester, '/stale', (cache) async {
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Stale-While-Revalidate'), findsOneWidget);
      expect(find.textContaining('Publish v3.1 release notes'), findsOneWidget);

      await tester.tap(find.text('Unmount Screen'));
      await tester.pump();
      expect(find.text('Re-mount Screen'), findsOneWidget);

      expect(
        tester.widget<FqueryDevtools>(find.byType(FqueryDevtools)).enabled,
        isTrue,
      );
      await tester.tap(find.text('fquery'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        find.byKey(const ValueKey('fquery_devtools_tab_queries')),
        findsOneWidget,
      );
    });
  });

  testWidgets('Optimistic demo rolls back on simulated error', (tester) async {
    await pumpRoute(tester, '/optimistic', (cache) async {
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Try adding a todo below'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('opt_fail_switch')));
      await tester.pump();
      await tester.enterText(find.byType(CupertinoTextField).first, 'Bad save');
      await tester.tap(find.text('Add'));
      await tester.pump();

      expect(find.text('Bad save (optimistic)'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Bad save (optimistic)'), findsNothing);
      expect(find.textContaining('rolled back optimistic insert'), findsOneWidget);
    });
  });

  testWidgets('Dependent, Infinite, GC, and Retry routes render cleanly', (
    tester,
  ) async {
    await pumpRoute(tester, '/dependent', (cache) async {
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Widget A (Header)'), findsOneWidget);
      await tester.tap(find.text('Dependent (enabled)'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Alice'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(find.text('• User #1 · Setup CacheProvider'), findsOneWidget);
    });

    await pumpRoute(tester, '/infinite', (cache) async {
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Loaded pages: 5 (max 3)'), findsOneWidget);
      await tester.tap(find.text('← Page 4'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Loaded pages: 4, 5 (max 3)'), findsOneWidget);
    });

    await pumpRoute(tester, '/gc', (cache) async {
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('In Memory'), findsOneWidget);
    });

    await pumpRoute(tester, '/retry', (cache) async {
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('Simulate 2 Errors -> Recover'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(find.textContaining('Recovered cleanly'), findsOneWidget);
    });
  });
}
