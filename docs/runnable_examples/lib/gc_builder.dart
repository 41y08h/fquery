// pubspec.yaml: fquery
// Run: flutter run
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

int _calls = 0;

Future<String> fetchProfile() async {
  _calls++;
  final n = _calls;
  await Future<void>.delayed(const Duration(milliseconds: 350));
  return 'User #42 · Call #$n';
}

final queryCache = QueryCache();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: GcBuilderDemoPage(),
      ),
    ),
  );
}

class GcBuilderDemoPage extends StatefulWidget {
  const GcBuilderDemoPage({super.key});

  @override
  State<GcBuilderDemoPage> createState() => _GcBuilderDemoPageState();
}

class _GcBuilderDemoPageState extends State<GcBuilderDemoPage> {
  bool mountA = true;
  bool mountB = true;
  Timer? pollTimer;

  @override
  void initState() {
    super.initState();
    pollTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    pollTimer?.cancel();
    super.dispose();
  }

  Widget _observer(String label, Duration duration) {
    return QueryBuilder<String, Exception>(
      options: QueryOptions(
        queryKey: QueryKey(['gc-profile']),
        queryFn: fetchProfile,
        cacheDuration: duration,
        staleDuration: const Duration(seconds: 30),
      ),
      builder: (context, query) => Card(
        child: ListTile(
          title: Text('$label (${duration.inSeconds}s)'),
          trailing: Text(query.data ?? 'Loading...'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    final key = QueryKey<String, Exception>(['gc-profile']);
    final exists = cache.queries.containsKey(key);
    final cached = cache.getQueryData<String, Exception>(['gc-profile']);

    return Scaffold(
      appBar: AppBar(title: const Text('Garbage Collection')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => setState(() => mountA = !mountA),
                  child: Text(mountA ? 'Unmount A (4s)' : 'Mount A (4s)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () => setState(() => mountB = !mountB),
                  child: Text(mountB ? 'Unmount B (8s)' : 'Mount B (8s)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              title: Text(exists ? 'Status: In Memory' : 'Status: Purged by GC'),
              subtitle: Text('Cached: ${cached ?? "null"}'),
            ),
          ),
          if (mountA) _observer('Observer A', const Duration(seconds: 4)),
          if (mountB) _observer('Observer B', const Duration(seconds: 8)),
        ],
      ),
    );
  }
}
