import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_runnable_examples/dependent_builder.dart'
    as dependent_builder;
import 'package:fquery_runnable_examples/dependent_hooks.dart'
    as dependent_hooks;
import 'package:fquery_runnable_examples/gc_builder.dart' as gc_builder;
import 'package:fquery_runnable_examples/gc_hooks.dart' as gc_hooks;
import 'package:fquery_runnable_examples/infinite_builder.dart'
    as infinite_builder;
import 'package:fquery_runnable_examples/infinite_hooks.dart'
    as infinite_hooks;
import 'package:fquery_runnable_examples/optimistic_builder.dart'
    as optimistic_builder;
import 'package:fquery_runnable_examples/optimistic_hooks.dart'
    as optimistic_hooks;
import 'package:fquery_runnable_examples/retry_builder.dart' as retry_builder;
import 'package:fquery_runnable_examples/retry_hooks.dart' as retry_hooks;
import 'package:fquery_runnable_examples/stale_builder.dart' as stale_builder;
import 'package:fquery_runnable_examples/stale_hooks.dart' as stale_hooks;

void main() {
  Future<void> smokeApp(
    WidgetTester tester,
    QueryCache cache,
    Widget page,
  ) async {
    await tester.pumpWidget(
      CacheProvider(
        cache: cache,
        child: MaterialApp(home: page),
      ),
    );
    try {
      await tester.pump(const Duration(milliseconds: 900));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      cache.removeQueries<dynamic, Exception>([]);
      await tester.pump(const Duration(seconds: 2));
    }
  }

  testWidgets('All 12 standalone runnable examples mount cleanly', (
    tester,
  ) async {
    await smokeApp(
      tester,
      stale_hooks.queryCache,
      const stale_hooks.StaleHooksDemoPage(),
    );
    await smokeApp(
      tester,
      stale_builder.queryCache,
      const stale_builder.StaleBuilderDemoPage(),
    );
    await smokeApp(
      tester,
      optimistic_hooks.queryCache,
      const optimistic_hooks.OptimisticHooksPage(),
    );
    await smokeApp(
      tester,
      optimistic_builder.queryCache,
      const optimistic_builder.OptimisticBuilderPage(),
    );
    await smokeApp(
      tester,
      dependent_hooks.queryCache,
      const dependent_hooks.DedupeDependentPage(),
    );
    await smokeApp(
      tester,
      dependent_builder.queryCache,
      const dependent_builder.DedupeDependentBuilderPage(),
    );
    await smokeApp(
      tester,
      infinite_hooks.queryCache,
      const infinite_hooks.InfiniteHooksPage(),
    );
    await smokeApp(
      tester,
      infinite_builder.queryCache,
      const infinite_builder.InfiniteBuilderPage(),
    );
    await smokeApp(
      tester,
      gc_hooks.queryCache,
      const gc_hooks.GcHooksDemoPage(),
    );
    await smokeApp(
      tester,
      gc_builder.queryCache,
      const gc_builder.GcBuilderDemoPage(),
    );
    await smokeApp(
      tester,
      retry_hooks.queryCache,
      const retry_hooks.RetryHooksDemoPage(),
    );
    await smokeApp(
      tester,
      retry_builder.queryCache,
      const retry_builder.RetryBuilderDemoPage(),
    );
  });
}
