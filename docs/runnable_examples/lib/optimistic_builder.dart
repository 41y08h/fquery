// pubspec.yaml: fquery
// Run: flutter run
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

class Todo {
  final int id;
  final String text;
  final bool isDone;
  const Todo({required this.id, required this.text, this.isDone = false});

  Todo copyWith({int? id, String? text, bool? isDone}) => Todo(
        id: id ?? this.id,
        text: text ?? this.text,
        isDone: isDone ?? this.isDone,
      );
}

class MockTodosApi {
  bool failNextWrite = false;
  int _nextId = 3;
  final List<Todo> _items = [
    const Todo(id: 1, text: 'Read optimistic guide', isDone: true),
    const Todo(id: 2, text: 'Toggle "Fail next write" to test rollback'),
  ];

  Future<List<Todo>> fetchAll() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return List<Todo>.from(_items);
  }

  Future<Todo> add(String text) async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (failNextWrite) {
      failNextWrite = false;
      throw Exception('Server rejected "$text"');
    }
    final created = Todo(id: _nextId++, text: text);
    _items.add(created);
    return created;
  }
}

final queryCache = QueryCache();
final api = MockTodosApi();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: OptimisticBuilderPage(),
      ),
    ),
  );
}

class OptimisticBuilderPage extends StatefulWidget {
  const OptimisticBuilderPage({super.key});

  @override
  State<OptimisticBuilderPage> createState() => _OptimisticBuilderPageState();
}

class _OptimisticBuilderPageState extends State<OptimisticBuilderPage> {
  final controller = TextEditingController();
  bool failNextWrite = false;
  String? feedback;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cache = CacheProvider.get(context);
    api.failNextWrite = failNextWrite;

    return Scaffold(
      appBar: AppBar(title: const Text('Optimistic Mutations')),
      body: MutationBuilder<Todo, Exception, String, List<Todo>>(
        api.add,
        onMutate: (text) async {
          final previous =
              cache.getQueryData<List<Todo>, Exception>(['todos']) ?? [];
          cache.setQueryData<List<Todo>, Exception>(['todos'], (curr) {
            return [
              ...(curr ?? []),
              Todo(id: -Random().nextInt(99999), text: '$text (optimistic)'),
            ];
          });
          return previous;
        },
        onError: (err, _, previous) {
          cache.setQueryData<List<Todo>, Exception>(
            ['todos'],
            (_) => previous ?? [],
          );
          setState(() {
            failNextWrite = false;
            feedback = '$err — rolled back!';
          });
        },
        onSuccess: (created, _, __) {
          setState(() => feedback = 'Saved "${created.text}"');
        },
        onSettled: (_, __, ___, ____) {
          cache.invalidateQueries<List<Todo>, Exception>(['todos']);
          controller.clear();
        },
        builder: (context, addMutation) {
          return QueryBuilder<List<Todo>, Exception>(
            options: QueryOptions(
              queryKey: QueryKey(['todos']),
              queryFn: api.fetchAll,
            ),
            builder: (context, todos) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          decoration: const InputDecoration(
                            hintText: 'New todo...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: addMutation.isPending
                            ? null
                            : () async {
                                final text = controller.text.trim();
                                if (text.isEmpty) return;
                                try {
                                  await addMutation.mutateAsync(text);
                                } catch (_) {}
                              },
                        child: Text(addMutation.isPending ? 'Saving...' : 'Add'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fail next write (test rollback)'),
                    value: failNextWrite,
                    onChanged: (v) => setState(() => failNextWrite = v),
                  ),
                  if (feedback != null)
                    Text(
                      feedback!,
                      style: TextStyle(
                        color: feedback!.contains('rolled back')
                            ? Colors.red
                            : Colors.green,
                      ),
                    ),
                  if (todos.isLoading && todos.data == null)
                    const Center(child: CircularProgressIndicator())
                  else
                    for (final item in todos.data ?? const <Todo>[])
                      ListTile(title: Text(item.text)),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
