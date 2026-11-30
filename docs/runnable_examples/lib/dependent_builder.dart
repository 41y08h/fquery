// pubspec.yaml: fquery
// Run: flutter run
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

class DemoUser {
  final int id;
  final String name;
  const DemoUser(this.id, this.name);
}

class MockUsersApi {
  int sharedCalls = 0;

  Future<String> fetchSharedUser() async {
    sharedCalls++;
    final n = sharedCalls;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return 'Alice Chen · Request #$n';
  }

  Future<List<DemoUser>> fetchUsers() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return const [
      DemoUser(1, 'Alice'),
      DemoUser(2, 'Marco'),
      DemoUser(3, 'Priya'),
    ];
  }

  Future<List<String>> fetchNotesForUser(int userId) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return [
      'User #$userId · Configure CacheProvider',
      'User #$userId · Set staleDuration',
    ];
  }
}

final queryCache = QueryCache();
final api = MockUsersApi();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: DedupeDependentBuilderPage(),
      ),
    ),
  );
}

class DedupeDependentBuilderPage extends StatefulWidget {
  const DedupeDependentBuilderPage({super.key});

  @override
  State<DedupeDependentBuilderPage> createState() =>
      _DedupeDependentBuilderPageState();
}

class _DedupeDependentBuilderPageState
    extends State<DedupeDependentBuilderPage> {
  int? selectedUserId;

  Widget _sharedCard(String title) {
    return QueryBuilder<String, Exception>(
      options: QueryOptions(
        queryKey: QueryKey(['shared-user']),
        queryFn: api.fetchSharedUser,
        staleDuration: Duration.zero,
      ),
      builder: (context, user) => Card(
        child: ListTile(
          title: Text(title),
          trailing: user.isFetching
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(user.data ?? 'Idle'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Deduplication & Dependent')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Text(
                'Request Deduplication',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => cache.invalidateQueries<String, Exception>(
                  ['shared-user'],
                  exact: true,
                ),
                child: const Text('Refetch Both'),
              ),
            ],
          ),
          _sharedCard('Widget A (AppBar)'),
          _sharedCard('Widget B (Profile Card)'),
          const SizedBox(height: 16),
          const Text(
            'Dependent Query (enabled)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          QueryBuilder<List<DemoUser>, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['users']),
              queryFn: api.fetchUsers,
            ),
            builder: (context, users) {
              if (users.isLoading) return const LinearProgressIndicator();
              return Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('None'),
                    selected: selectedUserId == null,
                    onSelected: (_) => setState(() => selectedUserId = null),
                  ),
                  for (final u in users.data ?? const <DemoUser>[])
                    ChoiceChip(
                      label: Text(u.name),
                      selected: selectedUserId == u.id,
                      onSelected: (_) => setState(() => selectedUserId = u.id),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          QueryBuilder<List<String>, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['user-notes', selectedUserId ?? 'none']),
              queryFn: () => api.fetchNotesForUser(selectedUserId ?? 0),
              enabled: selectedUserId != null,
            ),
            builder: (context, notes) {
              if (selectedUserId == null) {
                return const Text(
                  'Paused (enabled: false) — select a user above.',
                );
              }
              if (notes.isLoading && notes.isFetching) {
                return const CircularProgressIndicator();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final n in notes.data ?? const <String>[]) Text('• $n'),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
