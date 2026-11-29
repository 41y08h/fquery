import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_devtools/fquery_devtools.dart';

void main() {
  group('FqueryDevtools', () {
    late QueryCache cache;

    setUp(() {
      cache = QueryCache(
        defaultQueryOptions: DefaultQueryOptions(
          cacheDuration: Duration.zero,
        ),
      );
    });

    testWidgets('returns child directly when disabled', (tester) async {
      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: const FqueryDevtools(
            enabled: false,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text('App Body'),
            ),
          ),
        ),
      );

      expect(find.text('App Body'), findsOneWidget);
      expect(find.byKey(const ValueKey('fquery_devtools_toggle')), findsNothing);
    });

    testWidgets(
        'passes hits through when closed and opens/closes inspector drawer',
        (tester) async {
      var buttonTapped = 0;

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: FqueryDevtools(
            child: CupertinoApp(
              home: CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton(
                    onPressed: () => buttonTapped++,
                    child: const Text('Tap Me'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Tap Me'));
      await tester.pump();
      expect(buttonTapped, equals(1));

      await tester.tap(find.byKey(const ValueKey('fquery_devtools_toggle')));
      await tester.pump();

      expect(find.text('DevTools'), findsOneWidget);
      expect(find.text('No queries in QueryCache yet.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fquery_devtools_close')));
      await tester.pump();

      expect(find.text('DevTools'), findsNothing);
      expect(
        find.byKey(const ValueKey('fquery_devtools_toggle')),
        findsOneWidget,
      );
    });

    testWidgets(
        'displays live status badges, filters, search, details, and tree explorer inside CupertinoApp',
        (tester) async {
      final fetchingCompleter = Completer<String>();
      final observerFresh = QueryObserver<Map<String, Object?>, Exception>(
        cache: cache,
        queryKey: QueryKey(['todos', 'list']),
        staleDuration: const Duration(minutes: 5),
        queryFn: () async => {
          'title': 'Groceries',
          'meta': {'priority': 'high'},
        },
      );
      final observerFetching = QueryObserver<String, Exception>(
        cache: cache,
        queryKey: QueryKey(['profile', 'me']),
        queryFn: () => fetchingCompleter.future,
      );
      final observerError = QueryObserver<String, Exception>(
        cache: cache,
        queryKey: QueryKey(['failing', 'endpoint']),
        retryCount: 0,
        queryFn: () async => throw Exception('Network down'),
      );
      final observerInactive = QueryObserver<String, Exception>(
        cache: cache,
        queryKey: QueryKey(['stale', 'item']),
        cacheDuration: const Duration(minutes: 5),
        queryFn: () async => 'cached',
      );

      observerFresh.initialize();
      observerFetching.initialize();
      observerError.initialize();
      observerInactive.initialize();

      await tester.pump();
      observerInactive.dispose();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: FqueryDevtools(
            initialOpen: true,
            child: const CupertinoApp(
              home: CupertinoPageScaffold(
                child: Center(child: Text('Host App')),
              ),
            ),
          ),
        ),
      );

      expect(find.text('["todos","list"]'), findsOneWidget);
      expect(find.text('["profile","me"]'), findsOneWidget);
      expect(find.text('["failing","endpoint"]'), findsOneWidget);
      expect(find.text('["stale","item"]'), findsOneWidget);

      expect(find.text('Fetching'), findsOneWidget);
      expect(find.text('Fresh'), findsOneWidget);
      expect(find.text('Error'), findsOneWidget);
      expect(find.text('Inactive'), findsOneWidget);

      // Filter by Error
      await tester.tap(
        find.byKey(const ValueKey('fquery_devtools_filter_error')),
      );
      await tester.pump();

      expect(find.text('["failing","endpoint"]'), findsOneWidget);
      expect(find.text('["todos","list"]'), findsNothing);

      // Inspect error details
      await tester.tap(find.text('["failing","endpoint"]'));
      await tester.pump();
      expect(find.text('Error Explorer'), findsOneWidget);
      expect(find.text('Exception: Network down'), findsOneWidget);

      // Switch back to All and search by key
      await tester.tap(
        find.byKey(const ValueKey('fquery_devtools_filter_all')),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const ValueKey('fquery_devtools_search_input')),
        'todos',
      );
      await tester.pump();

      expect(find.text('["todos","list"]'), findsOneWidget);
      expect(find.text('["profile","me"]'), findsNothing);

      // Select todos query and inspect Data Tree Explorer
      await tester.tap(find.text('["todos","list"]'));
      await tester.pump();

      expect(find.text('Query Details'), findsOneWidget);
      expect(find.text('1 active (1 enabled)'), findsOneWidget);

      final detailsScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('fquery_devtools_details_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('"Groceries"'),
        100,
        scrollable: detailsScrollable,
      );
      await tester.pump();

      expect(find.text('Data Explorer'), findsOneWidget);
      expect(find.text('"Groceries"'), findsOneWidget);

      // Expand nested map node
      await tester.scrollUntilVisible(
        find.text('{1 key}'),
        80,
        scrollable: detailsScrollable,
      );
      await tester.tap(find.text('{1 key}'));
      await tester.pump();
      expect(find.text('"high"'), findsOneWidget);

      // Collapse all then Expand all
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('fquery_devtools_collapse_all')),
        -80,
        scrollable: detailsScrollable,
      );
      await tester.tap(
        find.byKey(const ValueKey('fquery_devtools_collapse_all')),
      );
      await tester.pump();
      expect(find.text('"high"'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('fquery_devtools_expand_all')),
      );
      await tester.pump();
      expect(find.text('"high"'), findsOneWidget);

      // Cleanup queries and GC timers
      fetchingCompleter.complete('ok');
      observerFresh.dispose();
      observerFetching.dispose();
      observerError.dispose();
      cache.removeQueries([]);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('uses single-pane navigation with Back button on compact screens',
        (tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final observer = QueryObserver<String, Exception>(
        cache: cache,
        queryKey: QueryKey(['mobile', 'item']),
        queryFn: () async => 'mobile-ok',
      );
      observer.initialize();
      await tester.pump();

      await tester.pumpWidget(
        CacheProvider(
          cache: cache,
          child: FqueryDevtools(
            initialOpen: true,
            child: const CupertinoApp(
              home: CupertinoPageScaffold(
                child: Center(child: Text('Mobile App')),
              ),
            ),
          ),
        ),
      );

      // In compact layout, list renders first without details prompt
      expect(find.text('["mobile","item"]'), findsOneWidget);
      expect(find.text('Query Details'), findsNothing);

      await tester.tap(find.text('["mobile","item"]'));
      await tester.pump();

      expect(find.text('Query Details'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('fquery_devtools_details_back')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('fquery_devtools_details_back')),
      );
      await tester.pump();

      expect(find.text('Query Details'), findsNothing);
      expect(find.text('["mobile","item"]'), findsOneWidget);

      observer.dispose();
      cache.removeQueries([]);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
