---
description: "Learn how QueryKey uniquely identifies, caches, matches prefixes, and synchronizes async state across Flutter widgets and observers."
---

# Query Keys

In `fquery`, a query is uniquely identified, cached, and synchronized across your application by its **`QueryKey`**.

At its core, a `QueryKey` wraps a `List<Object?>` (also aliased as `RawQueryKey`). It supports primitives, nested lists, and map structures:

```dart
QueryKey(['todos']);
QueryKey(['todos', 42]);
QueryKey(['todos', {'status': 'completed', 'page': 1}]);
```

## The Single Source of Truth

Think of a `QueryKey` as an **address in the cache**.

The `QueryCache` is a shared, reactive in-memory store. Whenever `fquery` encounters a query key:

- **If the key does not exist in the cache**: `fquery` creates a new cache entry and executes your `queryFn` to fetch the data.
- **If the key already exists in the cache**: `fquery` reuses the existing cache entry and returns the cached data immediately.

Every piece of asynchronous server state in your application has a single, canonical location in memory dictated solely by its `QueryKey`.

## Multiple Widgets, One Shared State

Because cached data is uniquely addressed by its key, **multiple widgets anywhere in your widget tree can subscribe to the exact same data simply by providing the same `QueryKey`**.

```mermaid
flowchart TD
    subgraph Widgets ["Widget Tree"]
        W1["Widget A<br/>UserAvatar"]
        W2["Widget B<br/>ProfileHeader"]
        W3["Widget C<br/>AccountSettings"]
    end

    subgraph Cache ["QueryCache"]
        CE["Cache Entry: ['user', 'me']<br/>Status: success · 3 Active Observers"]
    end

    subgraph Backend ["Remote API"]
        API["Backend Endpoint<br/>GET /user/me"]
    end

    W1 -.->|"Subscribes"| CE
    W2 -.->|"Subscribes"| CE
    W3 -.->|"Subscribes"| CE
    CE ==>|"Single in-flight request"| API
```

### What happens when widgets share a key?

1. **Automatic Request Deduplication**:
   If `Widget A` and `Widget B` mount simultaneously (e.g. in an app bar and a profile screen), `fquery` fires only **one network request**. Both widgets receive the result as soon as it resolves.

2. **Zero-Latency Navigation & Instant Display**:
   If `Widget A` has already fetched the data, `Widget B` renders the cached data **instantly upon mounting**—without white screens or loading spinners. A background revalidation will automatically keep it fresh if it is stale.

3. **Synchronized Rebuilding Across All Subscribed Widgets**:
   If either widget triggers a refetch, or if a mutation updates the cache via `cache.setQueryData(...)`, or if the key is invalidated (`cache.invalidateQueries(['user', 'me'])`), **every widget subscribed to that key rebuilds automatically with the new data**.

### Example: Sharing State Between Independent Widgets

You don't need to lift state up, pass callbacks down, or set up boilerplate state management solutions (like Bloc or Riverpod) just to share server state:

```dart
// Widget 1: Located in your AppBar
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key});

  @override
  Widget build(BuildContext context) {
    return QueryBuilder<User, Exception>(
      options: QueryOptions(
        queryKey: QueryKey(['user', 'me']),
        queryFn: api.getCurrentUser,
      ),
      builder: (context, query) {
        if (query.isLoading) {
          return const CircleAvatar(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (query.isError || query.data == null) {
          return const CircleAvatar(child: Icon(Icons.person));
        }
        return CircleAvatar(backgroundImage: NetworkImage(query.data!.avatarUrl));
      },
    );
  }
}

// Widget 2: Located deep down in your Settings or Profile page
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return QueryBuilder<User, Exception>(
      options: QueryOptions(
        queryKey: QueryKey(['user', 'me']), // Identical query key!
        queryFn: api.getCurrentUser,
      ),
      builder: (context, query) {
        if (query.isLoading) return const Text('Loading user...');
        if (query.isError) return Text('Error: ${query.error}');

        return Text('Welcome back, ${query.data!.name}!');
      },
    );
  }
}
```

Both `UserAvatar` and `ProfileHeader` listen to the exact same cache entry. If the user edits their profile and the cache is updated, both widgets reflect the change instantly.

## Deep Collection Equality

Unlike basic object equality (which compares instances by identity), `fquery_core` compares query keys using **deep collection equality** via `DeepCollectionEquality`.

This means:
1. Two different list instances with identical contents evaluate as equal:
   ```dart
   QueryKey(['todos', 1]) == QueryKey(['todos', 1]); // true
   ```
2. Nested maps are compared by their key/value entries, **regardless of key insertion order**:
   ```dart
   final k1 = QueryKey(['posts', {'id': 1, 'tag': 'news'}]);
   final k2 = QueryKey(['posts', {'tag': 'news', 'id': 1}]);

   print(k1 == k2); // true!
   ```

## Prefix vs Exact Matching

When performing cache operations like `invalidateQueries` and `removeQueries`, matching is hierarchical by default:

```dart
// Key hierarchy:
['todos']
['todos', 'detail', 1]
['todos', 'detail', 2]
['users']

// Prefix match: cache.invalidateQueries(['todos'])
// -> Matches ['todos'], ['todos', 'detail', 1], and ['todos', 'detail', 2]

// Exact match: cache.invalidateQueries(['todos'], exact: true)
// -> Matches ONLY ['todos']
```

## Best Practices for Keys

- **Make keys serializable**: Query keys should consist of JSON-encodable types (`String`, `int`, `double`, `bool`, `List`, `Map`).
- **Structure hierarchically**: Place general namespaces first, followed by filters, identifiers, or parameter maps:
  ```dart
  ['items', 'list', {'filter': 'active', 'sort': 'desc'}]
  ['items', 'detail', itemId]
  ```
- **Include all dependencies**: If your `queryFn` uses an ID or a filter variable, that variable **must** be included in the `QueryKey`:
  ```dart
  // BAD: queryFn uses userId, but key is static
  QueryObserver(queryKey: QueryKey(['profile']), queryFn: () => getProfile(userId));

  // GOOD: key changes whenever userId changes
  QueryObserver(queryKey: QueryKey(['profile', userId]), queryFn: () => getProfile(userId));
  ```
