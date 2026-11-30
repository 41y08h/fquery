// pubspec.yaml: fquery, flutter_hooks
// Run: flutter run
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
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
        home: DedupeDependentPage(),
      ),
    ),
  );
}

class DedupeDependentPage extends StatefulWidget {
  const DedupeDependentPage({super.key});

  @override
  State<DedupeDependentPage> createState() => _DedupeDependentPageState();
}

class _DedupeDependentPageState extends State<DedupeDependentPage> {
  int? selectedUserId;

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
          const _SharedObserverCard(title: 'Widget A (AppBar)'),
          const _SharedObserverCard(title: 'Widget B (Profile Card)'),
          const SizedBox(height: 16),
          const Text(
            'Dependent Query (enabled)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          _UserSelector(
            selectedUserId: selectedUserId,
            onChanged: (id) => setState(() => selectedUserId = id),
          ),
          const SizedBox(height: 8),
          _DependentNotes(userId: selectedUserId),
        ],
      ),
    );
  }
}

class _SharedObserverCard extends HookWidget {
  final String title;
  const _SharedObserverCard({required this.title});

  @override
  Widget build(BuildContext context) {
    final user = useQuery<String, Exception>(
      ['shared-user'],
      api.fetchSharedUser,
      context: context,
      staleDuration: Duration.zero,
    );
    return Card(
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
    );
  }
}

class _UserSelector extends HookWidget {
  final int? selectedUserId;
  final ValueChanged<int?> onChanged;
  const _UserSelector({
    required this.selectedUserId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final users = useQuery<List<DemoUser>, Exception>(
      ['users'],
      api.fetchUsers,
      context: context,
    );
    if (users.isLoading) return const LinearProgressIndicator();
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          label: const Text('None'),
          selected: selectedUserId == null,
          onSelected: (_) => onChanged(null),
        ),
        for (final u in users.data ?? const <DemoUser>[])
          ChoiceChip(
            label: Text(u.name),
            selected: selectedUserId == u.id,
            onSelected: (_) => onChanged(u.id),
          ),
      ],
    );
  }
}

class _DependentNotes extends HookWidget {
  final int? userId;
  const _DependentNotes({required this.userId});

  @override
  Widget build(BuildContext context) {
    final notes = useQuery<List<String>, Exception>(
      ['user-notes', userId ?? 'none'],
      () => api.fetchNotesForUser(userId ?? 0),
      context: context,
      enabled: userId != null,
    );
    if (userId == null) {
      return const Text('Paused (enabled: false) — select a user above.');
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
  }
}
