// pubspec.yaml: fquery, flutter_hooks
// Run: flutter run
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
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
        home: GcHooksDemoPage(),
      ),
    ),
  );
}

class GcHooksDemoPage extends StatefulWidget {
  const GcHooksDemoPage({super.key});

  @override
  State<GcHooksDemoPage> createState() => _GcHooksDemoPageState();
}

class _GcHooksDemoPageState extends State<GcHooksDemoPage> {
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
          if (mountA)
            const _GcObserverCard(
              label: 'Observer A',
              duration: Duration(seconds: 4),
            ),
          if (mountB)
            const _GcObserverCard(
              label: 'Observer B',
              duration: Duration(seconds: 8),
            ),
        ],
      ),
    );
  }
}

class _GcObserverCard extends HookWidget {
  final String label;
  final Duration duration;
  const _GcObserverCard({required this.label, required this.duration});

  @override
  Widget build(BuildContext context) {
    final query = useQuery<String, Exception>(
      ['gc-profile'],
      fetchProfile,
      context: context,
      cacheDuration: duration,
      staleDuration: const Duration(seconds: 30),
    );
    return Card(
      child: ListTile(
        title: Text('$label (${duration.inSeconds}s)'),
        trailing: Text(query.data ?? 'Loading...'),
      ),
    );
  }
}
