// pubspec.yaml: fquery
// Run: flutter run
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

final queryCache = QueryCache();

class MockStaleApi {
  int fetchCount = 0;
  bool failNextRefresh = false;

  Future<List<String>> fetchTodos() async {
    fetchCount++;
    final n = fetchCount;
    await Future<void>.delayed(const Duration(milliseconds: 550));
    if (failNextRefresh) {
      failNextRefresh = false;
      throw Exception('Simulated 503 error on fetch #$n');
    }
    return [
      'Publish release notes (sync #$n)',
      'Verify stale-while-revalidate (sync #$n)',
    ];
  }
}

final api = MockStaleApi();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: StaleBuilderDemoPage(),
      ),
    ),
  );
}

class StaleBuilderDemoPage extends StatefulWidget {
  const StaleBuilderDemoPage({super.key});

  @override
  State<StaleBuilderDemoPage> createState() => _StaleBuilderDemoPageState();
}

class _StaleBuilderDemoPageState extends State<StaleBuilderDemoPage> {
  bool isMounted = true;
  int staleSeconds = 6;

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Stale-While-Revalidate')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => setState(() => isMounted = !isMounted),
                child: Text(isMounted ? 'Unmount Screen' : 'Re-mount Screen'),
              ),
              OutlinedButton(
                onPressed: () => cache
                    .invalidateQueries<List<String>, Exception>(['stale-todos']),
                child: const Text('Invalidate'),
              ),
              ChoiceChip(
                label: const Text('stale: 0s'),
                selected: staleSeconds == 0,
                onSelected: (_) => setState(() => staleSeconds = 0),
              ),
              ChoiceChip(
                label: const Text('stale: 6s'),
                selected: staleSeconds == 6,
                onSelected: (_) => setState(() => staleSeconds = 6),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fail next background refresh'),
            value: api.failNextRefresh,
            onChanged: (v) => setState(() => api.failNextRefresh = v),
          ),
          const SizedBox(height: 8),
          if (!isMounted)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Unmounted — cached data remains in QueryCache.'),
              ),
            )
          else
            QueryBuilder<List<String>, Exception>(
              options: QueryOptions(
                queryKey: QueryKey(['stale-todos']),
                queryFn: api.fetchTodos,
                staleDuration: Duration(seconds: staleSeconds),
                retryCount: 0,
              ),
              builder: (context, todos) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Todos',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const Spacer(),
                            if (todos.isFetching)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            const SizedBox(width: 8),
                            Text('Calls: ${api.fetchCount}'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (todos.isLoading && todos.data == null)
                          const CircularProgressIndicator()
                        else ...[
                          if (todos.isRefetchError)
                            Text(
                              'Refresh failed (stale kept): ${todos.error}',
                              style: const TextStyle(color: Colors.orange),
                            ),
                          for (final item in todos.data ?? const <String>[])
                            Text('• $item'),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
