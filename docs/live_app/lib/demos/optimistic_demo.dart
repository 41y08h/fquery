import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_live_demos/mock_api.dart';

class OptimisticDemoScreen extends StatefulHookWidget {
  const OptimisticDemoScreen({super.key});

  @override
  State<OptimisticDemoScreen> createState() => _OptimisticDemoScreenState();
}

class _OptimisticDemoScreenState extends State<OptimisticDemoScreen> {
  final TextEditingController controller = TextEditingController();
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
    final api = LiveMockApi.instance;
    api.failNextTodoMutation = failNextWrite;

    final todos = useQuery<List<DemoTodo>, Exception>(
      ['opt-todos'],
      api.fetchTodos,
      context: context,
      staleDuration: const Duration(seconds: 15),
    );

    final toggleMutation =
        useMutation<DemoTodo, Exception, DemoTodo, List<DemoTodo>>(
      (todo) => api.toggleTodo(todo.id, !todo.isDone),
      debugLabel: 'toggleTodo',
      onMutate: (target) {
        final previous =
            cache.getQueryData<List<DemoTodo>, Exception>(['opt-todos']) ?? [];
        cache.setQueryData<List<DemoTodo>, Exception>(['opt-todos'], (curr) {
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
          cache.setQueryData<List<DemoTodo>, Exception>(
            ['opt-todos'],
            (_) => previous,
          );
        }
        setState(() {
          failNextWrite = false;
          feedback = '$err — rolled back checkbox';
        });
      },
      onSuccess: (_, __, ___) {
        setState(() => feedback = 'Updated item cleanly.');
      },
    );

    return MutationBuilder<DemoTodo, Exception, String, List<DemoTodo>>(
      api.addTodo,
      debugLabel: 'addTodo',
      onMutate: (text) async {
        final previous =
            cache.getQueryData<List<DemoTodo>, Exception>(['opt-todos']) ?? [];
        cache.setQueryData<List<DemoTodo>, Exception>(['opt-todos'], (curr) {
          return [
            ...(curr ?? []),
            DemoTodo(
              id: -Random().nextInt(100000),
              text: '$text (optimistic)',
            ),
          ];
        });
        return previous;
      },
      onError: (err, _, previous) {
        cache.setQueryData<List<DemoTodo>, Exception>(
          ['opt-todos'],
          (_) => previous ?? [],
        );
        setState(() {
          failNextWrite = false;
          feedback = '$err — rolled back optimistic insert';
        });
      },
      onSuccess: (created, _, __) {
        setState(() => feedback = 'Saved "${created.text}"');
      },
      onSettled: (_, __, ___, ____) {
        cache.invalidateQueries<List<DemoTodo>, Exception>(['opt-todos']);
        controller.clear();
      },
      builder: (context, addMutation) {
        final items = todos.data ?? const <DemoTodo>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
          children: [
            Row(
              children: [
                Expanded(
                  child: CupertinoTextField(
                    controller: controller,
                    placeholder: 'New todo item...',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CupertinoButton.filled(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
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
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Fail next write (test rollback)',
                  style: TextStyle(fontSize: 13),
                ),
                CupertinoSwitch(
                  key: const ValueKey('opt_fail_switch'),
                  value: failNextWrite,
                  onChanged: (v) {
                    setState(() {
                      failNextWrite = v;
                      api.failNextTodoMutation = v;
                    });
                  },
                ),
              ],
            ),
            if (feedback != null) ...[
              const SizedBox(height: 6),
              Text(
                feedback!,
                style: TextStyle(
                  fontSize: 12,
                  color: feedback!.contains('rolled back')
                      ? CupertinoColors.systemRed
                      : CupertinoColors.systemGreen,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (todos.isLoading && todos.data == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CupertinoActivityIndicator()),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: CupertinoColors.systemBackground.resolveFrom(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: CupertinoColors.separator.resolveFrom(context),
                  ),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      if (i > 0)
                        Container(
                          height: 0.5,
                          color: CupertinoColors.separator.resolveFrom(context),
                        ),
                      CupertinoListTile(
                        title: Text(
                          items[i].text,
                          style: TextStyle(
                            fontSize: 14,
                            decoration: items[i].isDone
                                ? TextDecoration.lineThrough
                                : null,
                            color: items[i].isDone
                                ? CupertinoColors.secondaryLabel
                                : CupertinoColors.label,
                          ),
                        ),
                        trailing: CupertinoCheckbox(
                          value: items[i].isDone,
                          onChanged: (_) => toggleMutation.mutate(items[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
