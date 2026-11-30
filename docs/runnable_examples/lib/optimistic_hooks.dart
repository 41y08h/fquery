// pubspec.yaml: fquery, flutter_hooks
// Run: flutter run
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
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

  Future<Todo> toggle(Todo item) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (failNextWrite) {
      failNextWrite = false;
      throw Exception('Failed updating #${item.id}');
    }
    final idx = _items.indexWhere((e) => e.id == item.id);
    if (idx != -1) {
      _items[idx] = _items[idx].copyWith(isDone: !item.isDone);
      return _items[idx];
    }
    throw Exception('Todo not found');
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
        home: OptimisticHooksPage(),
      ),
    ),
  );
}

class OptimisticHooksPage extends StatefulHookWidget {
  const OptimisticHooksPage({super.key});

  @override
  State<OptimisticHooksPage> createState() => _OptimisticHooksPageState();
}

class _OptimisticHooksPageState extends State<OptimisticHooksPage> {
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

    final todos = useQuery<List<Todo>, Exception>(
      ['todos'],
      api.fetchAll,
      context: context,
    );

    final addTodo = useMutation<Todo, Exception, String, List<Todo>>(
      api.add,
      onMutate: (text) {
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
        if (previous != null) {
          cache.setQueryData<List<Todo>, Exception>(
            ['todos'],
            (_) => previous,
          );
        }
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
    );

    final toggleTodo = useMutation<Todo, Exception, Todo, List<Todo>>(
      api.toggle,
      onMutate: (target) {
        final previous =
            cache.getQueryData<List<Todo>, Exception>(['todos']) ?? [];
        cache.setQueryData<List<Todo>, Exception>(['todos'], (curr) {
          return (curr ?? [])
              .map(
                (t) => t.id == target.id ? t.copyWith(isDone: !t.isDone) : t,
              )
              .toList();
        });
        return previous;
      },
      onError: (err, _, previous) {
        if (previous != null) {
          cache.setQueryData<List<Todo>, Exception>(
            ['todos'],
            (_) => previous,
          );
        }
        setState(() {
          failNextWrite = false;
          feedback = '$err — rolled back!';
        });
      },
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Optimistic Mutations')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  decoration: const InputDecoration(hintText: 'New todo...'),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: addTodo.isPending
                    ? null
                    : () {
                        final text = controller.text.trim();
                        if (text.isNotEmpty) addTodo.mutate(text);
                      },
                child: Text(addTodo.isPending ? 'Saving...' : 'Add'),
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
              CheckboxListTile(
                value: item.isDone,
                title: Text(item.text),
                onChanged: (_) => toggleTodo.mutate(item),
              ),
        ],
      ),
    );
  }
}
