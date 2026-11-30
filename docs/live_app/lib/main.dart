import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_devtools/fquery_devtools.dart';
import 'package:fquery_live_demos/demos/dependent_demo.dart';
import 'package:fquery_live_demos/demos/gc_demo.dart';
import 'package:fquery_live_demos/demos/infinite_demo.dart';
import 'package:fquery_live_demos/demos/optimistic_demo.dart';
import 'package:fquery_live_demos/demos/retry_demo.dart';
import 'package:fquery_live_demos/demos/stale_demo.dart';
import 'package:fquery_live_demos/mock_api.dart';

final demoQueryCache = QueryCache(
  defaultQueryOptions: DefaultQueryOptions(
    staleDuration: const Duration(seconds: 6),
    cacheDuration: const Duration(minutes: 5),
    retryCount: 1,
    retryDelay: const Duration(milliseconds: 500),
  ),
);

String normalizeDemoRoute(String raw) {
  final trimmed = raw.trim().replaceFirst(RegExp(r'^#'), '');
  final clean = trimmed.split('?').first;
  switch (clean) {
    case '/stale':
    case 'stale':
      return '/stale';
    case '/optimistic':
    case 'optimistic':
      return '/optimistic';
    case '/dependent':
    case 'dependent':
      return '/dependent';
    case '/infinite':
    case 'infinite':
      return '/infinite';
    case '/gc':
    case 'gc':
      return '/gc';
    case '/retry':
    case 'retry':
      return '/retry';
    default:
      return '/stale';
  }
}

void main() {
  final defaultRoute = PlatformDispatcher.instance.defaultRouteName;
  final queryDemo = Uri.base.queryParameters['demo'];
  final initialRoute = (defaultRoute != '/' && defaultRoute.isNotEmpty)
      ? normalizeDemoRoute(defaultRoute)
      : normalizeDemoRoute(queryDemo ?? '/stale');

  runApp(
    FqueryLiveDemoApp(
      cache: demoQueryCache,
      initialRoute: initialRoute,
    ),
  );
}

class FqueryLiveDemoApp extends StatefulWidget {
  final QueryCache cache;
  final String initialRoute;

  const FqueryLiveDemoApp({
    super.key,
    required this.cache,
    this.initialRoute = '/stale',
  });

  @override
  State<FqueryLiveDemoApp> createState() => _FqueryLiveDemoAppState();
}

class _FqueryLiveDemoAppState extends State<FqueryLiveDemoApp>
    with WidgetsBindingObserver {
  late String currentRoute = widget.initialRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final uri = routeInformation.uri;
    final rawTarget = uri.fragment.isNotEmpty
        ? uri.fragment
        : (uri.path.isNotEmpty && uri.path != '/')
            ? uri.path
            : (uri.queryParameters['demo'] ?? '/stale');
    final next = normalizeDemoRoute(rawTarget);
    if (next != currentRoute) {
      setState(() => currentRoute = next);
    }
    return true;
  }

  static const _titles = <String, String>{
    '/stale': 'Stale-While-Revalidate',
    '/optimistic': 'Optimistic Mutations',
    '/dependent': 'Dedupe & Dependent',
    '/infinite': 'Infinite Scroll',
    '/gc': 'Garbage Collection',
    '/retry': 'Retries & Cancellation',
  };

  @override
  Widget build(BuildContext context) {
    return CacheProvider(
      cache: widget.cache,
      child: FqueryDevtools(
        enabled: true,
        initialHeightFraction: 0.56,
        dataSerializer: (value) {
          if (value is DemoTodo) return value.toMap();
          if (value is DemoPage) return value.toMap();
          return value;
        },
        dataDeserializer: (key, json) {
          if (key.raw.isNotEmpty &&
              key.raw.first == 'opt-todos' &&
              json is List) {
            return json
                .whereType<Map>()
                .map((e) => DemoTodo.fromMap(Map<String, dynamic>.from(e)))
                .toList();
          }
          return json;
        },
        child: CupertinoApp(
          debugShowCheckedModeBanner: false,
          theme: const CupertinoThemeData(brightness: Brightness.light),
          home: CupertinoPageScaffold(
            backgroundColor: CupertinoColors.systemGroupedBackground,
            navigationBar: CupertinoNavigationBar(
              middle: Text(_titles[currentRoute] ?? 'fquery Demo'),
            ),
            child: SafeArea(
              child: switch (currentRoute) {
                '/optimistic' => const OptimisticDemoScreen(),
                '/dependent' => const DependentDemoScreen(),
                '/infinite' => const InfiniteDemoScreen(),
                '/gc' => const GcDemoScreen(),
                '/retry' => const RetryDemoScreen(),
                _ => const StaleDemoScreen(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
