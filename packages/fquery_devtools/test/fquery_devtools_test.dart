import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/devtools.dart';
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
      final errorScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('fquery_devtools_details_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Error Explorer'),
        80,
        scrollable: errorScrollable,
      );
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

    testWidgets(
      'query action bar executes Refetch, Invalidate, Reset, Remove, and Simulations',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var fetchCount = 0;
        final observerA = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['actions', 'a']),
          staleDuration: const Duration(minutes: 5),
          refetchOnMount: RefetchOnMount.never,
          queryFn: () async {
            fetchCount++;
            return 'run_$fetchCount';
          },
        );
        final observerInactive = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['actions', 'inactive']),
          cacheDuration: const Duration(minutes: 5),
          queryFn: () async => 'stale-cached',
        );
        final observerNarrow = QueryObserver<String, _NarrowTestError>(
          cache: cache,
          queryKey: QueryKey(['actions', 'narrow']),
          staleDuration: const Duration(minutes: 5),
          queryFn: () async => 'narrow-ok',
        );

        observerA.subscribe(1, () {});
        observerA.initialize();
        observerInactive.initialize();
        observerNarrow.subscribe(1, () {});
        observerNarrow.initialize();
        await tester.pump();
        await tester.pump(Duration.zero);
        observerInactive.dispose();

        await tester.pumpWidget(
          CacheProvider(
            cache: cache,
            child: FqueryDevtools(
              initialOpen: true,
              child: const CupertinoApp(
                home: CupertinoPageScaffold(child: SizedBox.shrink()),
              ),
            ),
          ),
        );

        // Select active query ['actions', 'a']
        await tester.tap(find.text('["actions","a"]'));
        await tester.pump();
        expect(fetchCount, equals(1));

        final detailsScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('fquery_devtools_details_scroll')),
              matching: find.byType(Scrollable),
            )
            .first;

        Future<void> scrollToText(String text, {double delta = 80}) async {
          final finder = find.text(text);
          if (finder.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              finder,
              delta,
              scrollable: detailsScrollable,
            );
          }
          await tester.ensureVisible(finder);
          await tester.pump();
        }

        Future<void> tapAction(String keyName) async {
          final finder = find.byKey(ValueKey(keyName));
          if (finder.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              finder,
              -80,
              scrollable: detailsScrollable,
            );
          }
          await tester.ensureVisible(finder);
          await tester.pump();
          await tester.tap(finder);
          await tester.pump();
        }

        await scrollToText('"run_1"');
        expect(find.text('"run_1"'), findsOneWidget);

        // Invalidate on active query records event and triggers observer refetch
        await tapAction('fquery_devtools_action_invalidate');
        await tester.pump(Duration.zero);
        expect(
          cache.events.any(
            (e) =>
                e.queryKey == QueryKey(['actions', 'a']) &&
                e.type == QueryCacheEventType.queryInvalidated,
          ),
          isTrue,
        );
        expect(fetchCount, equals(2));
        await scrollToText('"run_2"');
        expect(find.text('"run_2"'), findsOneWidget);

        // Refetch -> triggers queryFn again -> "run_3"
        await tapAction('fquery_devtools_action_refetch');
        await tester.pump(Duration.zero);
        expect(fetchCount, equals(3));
        await scrollToText('"run_3"');
        expect(find.text('"run_3"'), findsOneWidget);

        // Trigger Loading -> hides data and changes button to Restore Loading
        await tapAction('fquery_devtools_action_simulate_loading');
        expect(find.text('Restore Loading'), findsOneWidget);
        expect(find.text('"run_3"'), findsNothing);

        // Restore Loading -> brings back "run_3"
        await tapAction('fquery_devtools_action_simulate_loading');
        expect(find.text('Trigger Loading'), findsOneWidget);
        await scrollToText('"run_3"');
        expect(find.text('"run_3"'), findsOneWidget);

        // Trigger Error -> renders Error Explorer with simulated exception
        await tapAction('fquery_devtools_action_simulate_error');
        expect(find.text('Restore Error'), findsOneWidget);
        expect(find.text('Error Explorer'), findsOneWidget);
        expect(find.text('Exception: Simulated DevTools error'), findsOneWidget);

        // Restore Error -> removes Error Explorer and restores "run_3"
        await tapAction('fquery_devtools_action_simulate_error');
        expect(find.text('Trigger Error'), findsOneWidget);
        expect(find.text('Error Explorer'), findsNothing);
        await scrollToText('"run_3"');
        expect(find.text('"run_3"'), findsOneWidget);

        // Reset -> resets and refetches ("run_4")
        await tapAction('fquery_devtools_action_reset');
        await tester.pump(Duration.zero);
        expect(fetchCount, equals(4));
        await scrollToText('"run_4"');
        expect(find.text('"run_4"'), findsOneWidget);

        // Select inactive query, Invalidate keeps isInvalidated=true, then Remove deletes it
        await tester.tap(find.text('["actions","inactive"]'));
        await tester.pump();
        await tapAction('fquery_devtools_action_invalidate');
        expect(
          cache
              .get<String, Exception>(QueryKey(['actions', 'inactive']))
              .isInvalidated,
          isTrue,
        );
        await tapAction('fquery_devtools_action_remove');
        expect(find.text('["actions","inactive"]'), findsNothing);

        // Narrow TError query displays explanatory message on Trigger Error
        await tester.tap(find.text('["actions","narrow"]'));
        await tester.pump();
        await tapAction('fquery_devtools_action_simulate_error');
        expect(
          find.text(
            'Query error type is stricter than Exception and cannot hold a simulated Exception.',
          ),
          findsOneWidget,
        );

        observerA.dispose();
        observerNarrow.dispose();
        cache.removeQueries([]);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'inline JSON editor validates JSON, supports Cancel, and saves via dataDeserializer',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final todoObserver = QueryObserver<_DevtoolsTodo, Exception>(
          cache: cache,
          queryKey: QueryKey(['todos', 'single']),
          staleDuration: const Duration(minutes: 5),
          queryFn: () async => const _DevtoolsTodo(title: 'Milk', done: false),
        );
        todoObserver.subscribe(1, () {});
        todoObserver.initialize();
        await tester.pump();

        await tester.pumpWidget(
          CacheProvider(
            cache: cache,
            child: FqueryDevtools(
              initialOpen: true,
              dataSerializer: (value) {
                if (value is _DevtoolsTodo) {
                  return {'title': value.title, 'done': value.done};
                }
                return value;
              },
              dataDeserializer: (key, json) {
                if (key == QueryKey(['todos', 'single']) && json is Map) {
                  return _DevtoolsTodo(
                    title: json['title'] as String,
                    done: json['done'] as bool,
                  );
                }
                return json;
              },
              child: const CupertinoApp(
                home: CupertinoPageScaffold(child: SizedBox.shrink()),
              ),
            ),
          ),
        );

        await tester.tap(find.text('["todos","single"]'));
        await tester.pump();

        final detailsScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('fquery_devtools_details_scroll')),
              matching: find.byType(Scrollable),
            )
            .first;

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('fquery_devtools_edit_data')),
          80,
          scrollable: detailsScrollable,
        );
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_edit_data')),
        );
        await tester.pump();

        // Enter invalid JSON and press Save -> displays validation error
        await tester.enterText(
          find.byKey(const ValueKey('fquery_devtools_data_editor_input')),
          '{invalid-json',
        );
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_save_data')),
        );
        await tester.pump();
        expect(find.textContaining('Invalid JSON'), findsOneWidget);

        // Press Cancel -> exits edit mode preserving "Milk"
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_cancel_edit')),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('fquery_devtools_save_data')),
          findsNothing,
        );
        expect(
          cache.getQueryData<_DevtoolsTodo, Exception>(['todos', 'single'])?.title,
          equals('Milk'),
        );

        // Re-open Edit JSON, enter valid JSON, Save -> deserializes & updates cache
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('fquery_devtools_edit_data')),
          80,
          scrollable: detailsScrollable,
        );
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_edit_data')),
        );
        await tester.pump();

        await tester.enterText(
          find.byKey(const ValueKey('fquery_devtools_data_editor_input')),
          '{"title": "Eggs", "done": true}',
        );
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_save_data')),
        );
        await tester.pump();

        final updated =
            cache.getQueryData<_DevtoolsTodo, Exception>(['todos', 'single']);
        expect(updated?.title, equals('Eggs'));
        expect(updated?.done, isTrue);
        expect(find.text('"Eggs"'), findsOneWidget);

        todoObserver.dispose();
        cache.removeQueries([]);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'Mutations tab inspects MutationBuilder entries, variables/results, filters, and clears inactive',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final failingObserver = MutationObserver<String, Exception, String, void>(
          cache: cache,
          debugLabel: 'failingMutation',
          options: MutationOptions(
            mutationFn: (arg) async => throw Exception('mut fail: $arg'),
          ),
        );

        await tester.pumpWidget(
          CacheProvider(
            cache: cache,
            child: FqueryDevtools(
              initialOpen: true,
              child: CupertinoApp(
                home: CupertinoPageScaffold(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: MutationBuilder<String, Exception,
                        Map<String, Object?>, void>(
                      (vars) async => 'done:${vars['task']}',
                      debugLabel: 'createTodo',
                      builder: (context, mutation) {
                        return CupertinoButton(
                          key: const ValueKey('run_create_todo'),
                          onPressed: () => mutation.mutate({'task': 'Ship v2'}),
                          child: const Text('Run Mutation'),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Idle mounted MutationBuilder and MutationObserver create zero entries
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_tab_mutations')),
        );
        await tester.pump();
        expect(find.text('No tracked mutations yet.'), findsOneWidget);

        // Execute active MutationBuilder + failing observer (then dispose it)
        await tester.tap(find.byKey(const ValueKey('run_create_todo')));
        await tester.pump();
        await tester.pump(Duration.zero);

        failingObserver.mutate('bad');
        await tester.pump();
        await tester.pump(Duration.zero);
        failingObserver.dispose();

        expect(find.text('createTodo'), findsOneWidget);
        expect(find.text('failingMutation'), findsOneWidget);

        // Select createTodo and verify Variables + Result Data render
        await tester.tap(find.text('createTodo'));
        await tester.pump();

        expect(find.text('createTodo'), findsNWidgets(2));
        expect(find.text('Active (mounted)'), findsOneWidget);
        expect(find.text('Variables'), findsOneWidget);
        expect(find.text('Result Data'), findsOneWidget);
        expect(find.text('"Ship v2"'), findsOneWidget);
        expect(find.text('"done:Ship v2"'), findsOneWidget);

        // Filter by Error -> removed from list pane (remains only in details until deselected)
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_mut_filter_error')),
        );
        await tester.pump();
        expect(find.text('failingMutation'), findsOneWidget);
        expect(find.text('createTodo'), findsOneWidget);

        await tester.tap(find.text('failingMutation'));
        await tester.pump();
        expect(find.text('createTodo'), findsNothing);
        expect(find.text('Mutation Error'), findsOneWidget);
        expect(find.text('Exception: mut fail: bad'), findsOneWidget);

        // Reset filter to All, then Clear Inactive drops failingMutation
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_mut_filter_all')),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_clear_mutations')),
        );
        await tester.pump();

        expect(find.text('failingMutation'), findsNothing);
        expect(find.text('createTodo'), findsOneWidget);

        cache.clearMutations();
        cache.removeQueries([]);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'Timeline tab displays events, filters Errors only, clears, and jumps to query on tap',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final okObserver = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['tl', 'ok']),
          staleDuration: const Duration(minutes: 5),
          queryFn: () async => 'timeline-yes',
        );
        final errObserver = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['tl', 'err']),
          staleDuration: const Duration(minutes: 5),
          retryCount: 0,
          queryFn: () async => throw Exception('boom_tl'),
        );

        okObserver.subscribe(1, () {});
        errObserver.subscribe(1, () {});
        okObserver.initialize();
        errObserver.initialize();
        await tester.pump();
        await tester.pump(Duration.zero);

        await tester.pumpWidget(
          CacheProvider(
            cache: cache,
            child: FqueryDevtools(
              initialOpen: true,
              child: const CupertinoApp(
                home: CupertinoPageScaffold(child: SizedBox.shrink()),
              ),
            ),
          ),
        );

        // Open Timeline tab
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_tab_timeline')),
        );
        await tester.pump();

        expect(find.text('["tl","ok"]'), findsWidgets);
        expect(find.text('["tl","err"]'), findsWidgets);

        // Errors only hides non-error events
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_timeline_errors_only')),
        );
        await tester.pump();
        expect(find.text('["tl","ok"]'), findsNothing);
        expect(find.text('["tl","err"]'), findsWidgets);

        // Disable Errors only and tap ["tl","ok"] -> jumps to Queries tab with details open
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_timeline_errors_only')),
        );
        await tester.pump();

        await tester.tap(find.text('["tl","ok"]').first);
        await tester.pump();

        expect(find.text('Query Details'), findsOneWidget);
        final detailsScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('fquery_devtools_details_scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('"timeline-yes"'),
          80,
          scrollable: detailsScrollable,
        );
        expect(find.text('"timeline-yes"'), findsOneWidget);

        // Return to Timeline tab and Clear
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_tab_timeline')),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_clear_timeline')),
        );
        await tester.pump();
        expect(find.text('No cache events recorded yet.'), findsOneWidget);

        okObserver.dispose();
        errObserver.dispose();
        cache.removeQueries([]);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'query action bar Enable and Disable toggles observer fetching, flags, and timeline',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var fetchCount = 0;
        final pausedObserver = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['toggle', 'paused']),
          enabled: false,
          staleDuration: const Duration(minutes: 5),
          queryFn: () async {
            fetchCount++;
            return 'enabled-now';
          },
        );
        final inactiveObserver = QueryObserver<String, Exception>(
          cache: cache,
          queryKey: QueryKey(['toggle', 'inactive']),
          cacheDuration: const Duration(minutes: 5),
          queryFn: () async => 'cached',
        );

        pausedObserver.subscribe(1, () {});
        pausedObserver.initialize();
        inactiveObserver.initialize();
        await tester.pump();
        await tester.pump(Duration.zero);
        inactiveObserver.dispose();

        await tester.pumpWidget(
          CacheProvider(
            cache: cache,
            child: FqueryDevtools(
              initialOpen: true,
              child: const CupertinoApp(
                home: CupertinoPageScaffold(child: SizedBox.shrink()),
              ),
            ),
          ),
        );

        // Select disabled query -> displays Enable button, 0 enabled, and disabled flag
        await tester.tap(find.text('["toggle","paused"]'));
        await tester.pump();
        expect(fetchCount, equals(0));
        expect(find.text('Enable'), findsOneWidget);
        expect(find.text('1 active (0 enabled)'), findsOneWidget);
        expect(find.text('disabled'), findsOneWidget);

        // Tap Refetch while disabled -> does nothing
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_action_refetch')),
        );
        await tester.pump();
        expect(fetchCount, equals(0));

        // Tap Enable -> enables observer, triggers fetch, switches button to Disable
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_action_toggle_enabled')),
        );
        await tester.pump();
        await tester.pump(Duration.zero);

        expect(fetchCount, equals(1));
        expect(find.text('Disable'), findsOneWidget);
        expect(find.text('1 active (1 enabled)'), findsOneWidget);

        final detailsScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('fquery_devtools_details_scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('"enabled-now"'),
          80,
          scrollable: detailsScrollable,
        );
        expect(find.text('"enabled-now"'), findsOneWidget);

        // Tap Disable -> disables observer and shows disabled flag again
        final toggleBtn =
            find.byKey(const ValueKey('fquery_devtools_action_toggle_enabled'));
        await tester.ensureVisible(toggleBtn);
        await tester.tap(toggleBtn);
        await tester.pump();

        expect(find.text('Enable'), findsOneWidget);
        expect(find.text('1 active (0 enabled)'), findsOneWidget);
        expect(find.text('disabled'), findsOneWidget);

        // Timeline displays Enabled and Disabled events
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_tab_timeline')),
        );
        await tester.pump();
        expect(find.text('Enabled'), findsOneWidget);
        expect(find.text('Disabled'), findsOneWidget);

        // Return to Queries tab and verify inactive entry keeps toggle button disabled
        await tester.tap(
          find.byKey(const ValueKey('fquery_devtools_tab_queries')),
        );
        await tester.pump();
        await tester.tap(find.text('["toggle","inactive"]'));
        await tester.pump();
        expect(find.text('0 active (0 enabled)'), findsOneWidget);
        expect(find.text('Enable'), findsOneWidget);
        await tester.tap(toggleBtn);
        await tester.pump();
        expect(find.text('0 active (0 enabled)'), findsOneWidget);

        pausedObserver.dispose();
        cache.removeQueries([]);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      },
    );
  });
}

class _NarrowTestError implements Exception {}

class _DevtoolsTodo {
  final String title;
  final bool done;

  const _DevtoolsTodo({
    required this.title,
    required this.done,
  });
}
