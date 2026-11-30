// pubspec.yaml: fquery
// Run: flutter run
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

class MockFlakyApi {
  int attemptCount = 0;
  int failuresRemaining = 0;

  Future<String> fetchData() async {
    attemptCount++;
    final attempt = attemptCount;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw Exception('Transient socket error on call #$attempt');
    }
    return 'Recovered cleanly on call #$attempt';
  }
}

final queryCache = QueryCache();
final api = MockFlakyApi();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RetryBuilderDemoPage(),
      ),
    ),
  );
}

class RetryBuilderDemoPage extends StatefulWidget {
  const RetryBuilderDemoPage({super.key});

  @override
  State<RetryBuilderDemoPage> createState() => _RetryBuilderDemoPageState();
}

class _RetryBuilderDemoPageState extends State<RetryBuilderDemoPage> {
  bool isEnabled = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Retries & Cancellation')),
      body: QueryBuilder<String, Exception>(
        options: QueryOptions(
          queryKey: QueryKey(['retry-flaky']),
          queryFn: api.fetchData,
          enabled: isEnabled,
          retryCount: 2,
          retryDelay: const Duration(milliseconds: 1100),
          refetchOnMount: RefetchOnMount.never,
        ),
        builder: (context, query) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Observer enabled (toggle off mid-retry to cancel)',
                  ),
                  value: isEnabled,
                  onChanged: (v) => setState(() => isEnabled = v),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          isEnabled = true;
                          api.failuresRemaining = 2;
                        });
                        query.refetch();
                      },
                      child: const Text('Simulate 2 Errors -> Recover'),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        setState(() {
                          isEnabled = true;
                          api.failuresRemaining = 5;
                        });
                        query.refetch();
                      },
                      child: const Text('Exhaust Retries'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  !isEnabled
                      ? 'Paused / Cancelled (enabled: false)'
                      : query.isFetching
                          ? 'RetryResolver running (calls: ${api.attemptCount})...'
                          : query.isError
                              ? '${query.error}'
                              : (query.data ?? 'Ready'),
                  style: TextStyle(color: query.isError ? Colors.red : null),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
