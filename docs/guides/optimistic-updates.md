---
description: "Deliver zero-latency Flutter UI updates using optimistic mutation snapshots in onMutate, automatic onError rollbacks, and onSettled sync."
---

# Optimistic Updates

Optimistic UI updates immediately render the expected result of a mutation before the server responds, giving users the perception of an instantaneous application.

If the mutation succeeds, the server's definitive response updates the cache. If the mutation fails, the application smoothly rolls back to the previous snapshot.

## Try It Live

Add or toggle todos in the live Flutter app, then switch on **Fail next write** to watch `onMutate` snapshot and `onError` automatic rollback:

<FlutterLiveDemo
  demo="optimistic"
  title="Optimistic Mutations & Rollback"
  subtitle="Uses onMutate snapshot + onError cache restoration + onSettled invalidation."
  badge="Live App + Runnable Code"
>
<template #hook>

<<< @/runnable_examples/lib/optimistic_hooks.dart

</template>
<template #builder>

<<< @/runnable_examples/lib/optimistic_builder.dart

</template>
</FlutterLiveDemo>

## The Optimistic Update Pattern

In `fquery_core`, optimistic updates are handled in four steps using `MutationObserver`:

1. **`onMutate`**:
   - Capture a snapshot of current query data.
   - Optimistically mutate the cache using `setQueryData`.
   - Return the snapshot as the **context**.
2. **`mutationFn`**:
   - Send the asynchronous request to the server.
3. **`onError`**:
   - If an error occurs, use the snapshot returned in context to revert the cache.
4. **`onSettled`**:
   - Invalidate the query to ensure the client stays in exact sync with the server.

## Complete Example

```dart
final addTodoMutation = MutationObserver<Todo, Exception, String, List<Todo>>(
  options: MutationOptions(
    mutationFn: (text) => api.addTodo(text),

    onMutate: (newTodoText) async {
      // 1. Snapshot previous state
      final previousTodos = cache.getQueryData<List<Todo>, Exception>(['todos']) ?? [];

      // 2. Optimistically update cache with temporary item
      final optimisticTodo = Todo(id: -1, text: newTodoText, isPending: true);
      cache.setQueryData<List<Todo>, Exception>(['todos'], (current) {
        return [...(current ?? []), optimisticTodo];
      });

      // 3. Return snapshot context for potential rollback
      return previousTodos;
    },

    onError: (error, variables, rollbackSnapshot) {
      // Rollback to previous state on failure
      if (rollbackSnapshot != null) {
        cache.setQueryData<List<Todo>, Exception>(['todos'], (_) => rollbackSnapshot);
      }
      print('Failed to add todo: $error');
    },

    onSettled: (data, error, variables, context) {
      // Refetch in background to guarantee accuracy
      cache.invalidateQueries(['todos']);
    },
  ),
);
```
