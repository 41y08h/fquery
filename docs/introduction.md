---
description: "Why fquery? Declarative asynchronous state management and caching for Flutter & Dart, inspired by TanStack Query."
---

# Introduction

**`fquery`** is a declarative **asynchronous state management and caching library** for Flutter and Dart, heavily inspired by [TanStack Query](https://tanstack.com/query).

If you are building an app that reads or updates data asynchronously — from a REST API, GraphQL server, Firebase, local SQLite database, device storage, or any custom `Future` — `fquery` handles the entire data lifecycle for you: fetching, caching, deduplicating requests, retrying failures, updating stale data in the background, managing pagination, and coordinating mutations cleanly.

> [!NOTE] Network-layer agnostic
> `fquery` does **not** make HTTP requests itself. You keep using whatever client you prefer (`http`, `dio`, `chopper`, GraphQL clients, Supabase, Firebase, Drift, etc.). You simply pass any `Future` or `FutureOr`-returning function to `fquery`, and it manages the state around that asynchronous work.

At a high level, the library is split into two packages:

- **`fquery_core`**: A pure Dart engine containing `QueryCache`, `QueryObserver`, `InfiniteQueryObserver`, `MutationObserver`, `QueriesObserver`, and `RetryResolver`. It has zero Flutter dependencies and can run in CLI tools, servers, or unit tests.
- **`fquery`**: The Flutter integration built on top of `fquery_core` (and re-exporting it so you only need `import 'package:fquery/fquery.dart';`). It gives you declarative builder widgets (`QueryBuilder`, `MutationBuilder`, `InfiniteQueryBuilder`, `QueriesBuilder`, `IsFetchingBuilder`) as well as optional `flutter_hooks` bindings (`useQuery`, `useMutation`, `useInfiniteQuery`, `useQueries`, `useIsFetching`).

## The Core Problem: Client State vs. Server State

Most developers start learning Flutter with **client state** tools: `StatefulWidget` (`setState`), `ValueNotifier`, `ChangeNotifier` / `Provider`, `Bloc`, or `Riverpod`. Those tools work great for local UI state, so it is natural to try using them for API data too.

That is where trouble starts, because **client state** and **server (asynchronous) state** obey completely different rules:

| Dimension | Client State | Server / Asynchronous State |
| :--- | :--- | :--- |
| **Where it lives** | Synchronously in local app memory | Remotely on a server, backend API, or async disk store |
| **Ownership** | Owned exclusively by your Flutter app | Shared across users, devices, tabs, and background jobs |
| **Access speed** | Instant (`0ms`), never throws network errors | Asynchronous, variable latency, can time out or fail mid-flight |
| **Freshness** | Always exact as of your last assignment | Becomes potentially outdated the moment it arrives |
| **Lifecycle** | Tied tightly to a widget or controller instance | Frequently reused across multiple screens and route transitions |

Because server state lives outside your app:

1. You do not know if the copy currently on screen still matches the backend a minute later.
2. Multiple unrelated widgets (an avatar in an `AppBar`, a header on a profile page, a settings tile) often need the exact same piece of data at the exact same time.
3. Requests are frequently started and then abandoned midway when the user taps "Back" or navigates elsewhere.
4. Saving changes (`POST` / `PUT` / `DELETE`) needs to keep all previously fetched lists and detail screens synchronized without forcing users to pull-to-refresh everywhere.

`fquery` is **not** meant to replace your UI state manager for things like "is the sidebar open?", "which tab is selected?", or "what text is currently in this search box?". Instead, it removes asynchronous server state from your general state stores so they stay small, synchronous, and simple.

## Why Existing Flutter Solutions Have Limits

Before reaching for a dedicated query cache, Flutter developers typically rely on one of four approaches. Each works in a toy counter or single-screen demo, and each breaks down as soon as screens, navigation, and mutations multiply.

### 1. `StatefulWidget` + `initState` + `setState`

The first instinct in Flutter is tracking loading, data, and error fields directly inside a `State` class:

```dart
class _TodosPageState extends State<TodosPage> {
  bool _isLoading = true;
  List<Todo>? _todos;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadTodos();
  }

  Future<void> _loadTodos() async {
    try {
      final todos = await api.fetchTodos();
      if (!mounted) return; // Easy to forget!
      setState(() {
        _todos = todos;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _isLoading = false;
      });
    }
  }
}
```

As soon as this runs in a real app, several limits appear:

- **Lifecycle hazards**: Forget one `if (!mounted) return;` check when a user pops the route before the request finishes, and Flutter throws `setState() called after dispose()`.
- **No memory across navigations**: Pop the page and push it again two seconds later — `initState()` starts over from `_isLoading = true`, throwing away what was already fetched and flashing a loading spinner again.
- **No request sharing**: If two widgets on the same screen both fetch the user profile this way, the app makes two identical API calls.
- **Race conditions on changing parameters**: If `didUpdateWidget` starts a new fetch when `widget.userId` switches from `1` to `2`, an older slow response for `1` finishing last can silently overwrite the UI for `2`.
- **No retries or background refresh**: Automatic retries on flaky mobile networks, periodic polling, and silent background refreshing all have to be hand-built from scratch inside every widget.

### 2. `FutureBuilder`

Flutter includes `FutureBuilder`, so many beginners reach for it assuming it solves async UI. In reality, `FutureBuilder` is built for displaying a **single, one-off `Future`**, not managing synchronized server data:

- **The rebuild trap**: Writing `FutureBuilder(future: api.fetchTodos(), ...)` directly inside `build()` fires a brand-new HTTP request every time Flutter rebuilds that widget (opening the keyboard, resizing the window, parent `setState`, theme toggles). To avoid this, you still have to turn the widget into a `StatefulWidget` and store `late Future<List<Todo>> _future` inside `initState()`.
- **Isolated per widget**: `FutureBuilder` has no concept of keys or shared storage. Another screen cannot read its value, deduplicate an in-flight call with it, or tell it to refresh after an item is edited.
- **Spinner flicker on refresh**: Reassigning `_future` moves `ConnectionState` back to `waiting`, clearing or flickering the UI if you want to keep showing existing items while refreshing in the background.
- **No retry, cancellation, or error recovery policy**: If a request fails transiently on 3G/4G, `FutureBuilder` immediately stops at an error snapshot with no built-in retry resolver.

### 3. General State Containers (`Provider` / `ChangeNotifier`, `Bloc` / `Cubit`, Singleton Caches)

To share data between screens, teams often move API calls into a `ChangeNotifier`, `Bloc`, `Cubit`, or a global service holding a `Map`. While these tools cleanly decouple UI from business logic, they are **general-purpose state containers**, not specialized server caches. Over time, every team ends up re-implementing a custom, fragile query framework per endpoint:

- **Repetitive state boilerplate**: Every feature needs its own `Loading` / `Loaded` / `Error` classes (or `isLoading`, `isRefreshing`, `errorMessage` flags), event/method handlers, and `try`/`catch` boilerplate.
- **Hand-rolled deduplication**: Preventing two widgets mounted on the same frame from triggering duplicate `fetchUser()` calls requires tracking in-flight `Future`s or `Completer`s yourself.
- **Manual freshness tracking**: Distinguishing "we have cached data that is still fresh for 30 seconds" from "show cached data immediately while silently fetching an update in the background" requires storing timestamps and writing staleness checks everywhere.
- **Unbounded memory leaks**: Putting cached maps inside app-wide `Provider`s or singletons keeps every visited detail page (`user/1`, `user/2`, `search?q=...`) in RAM **forever**. Removing unused cache entries safely requires building reference-counted timers that start when the last listener unmounts and cancel if a listener returns.
- **Mutation and invalidation wiring**: After creating, editing, or deleting a record, every affected `Bloc`/`ChangeNotifier` has to be manually notified, and optimistic updates with safe error rollbacks turn into sprawling imperative code.
- **Pagination complexity**: Infinite lists require coordinating `pages`, `pageParams`, forward/backward loading indicators, `maxPages` trimming, and sequential refetches without mixing stale and fresh pages.

### 4. Async Providers (such as Riverpod's `FutureProvider`)

Modern reactive tools like Riverpod's `FutureProvider` remove much of the `Loading`/`Data`/`Error` class boilerplate by exposing `AsyncValue`, which is a big step forward for one-off async reads. However, general async providers still hit clear limits when used as a full server-state cache:

- **Binary cache lifetime (`keepAlive` vs `autoDispose`)**: Without `.autoDispose`, watched providers live in memory forever; *with* `.autoDispose`, state is destroyed immediately when the last widget unmounts — meaning navigating back one second later throws away the result and forces a fresh loading state unless you hand-wire custom `Timer` + `ref.keepAlive()` links everywhere.
- **Stale-while-revalidate requires manual orchestration**: Separately controlling "how long data is fresh before silently revalidating in the background" (`staleDuration`) versus "how long inactive data stays in memory after unmount" (`cacheDuration`) is not built in cleanly out of the box.
- **Missing specialized query primitives**: Bi-directional infinite pagination, automatic prefix-based cache invalidation across parameterized keys (e.g. invalidating every `['todos', ...]` variant in one call), mutation concurrency guards with `onMutate` rollback context, and typed `RetryResolver` backoff still have to be written yourself.

## How `fquery` Solves These Problems

`fquery` replaces ad-hoc loading flags, manual `Map` caches, and fragile `mounted` checks with a cohesive architecture centered around one shared `QueryCache` and lightweight `Observer`s.

```mermaid
flowchart TD
    subgraph UI ["Widgets & Hooks (UI Layer)"]
        W1["Query A (Widget / Hook)<br/>Key: ['todos']"]
        W2["Query B (Widget / Hook)<br/>Key: ['todos']"]
        M1["Mutation<br/>onSettled: invalidate ['todos']"]
    end

    subgraph Core ["fquery_core"]
        OBS1["QueryObserver A"]
        OBS2["QueryObserver B"]
        QC["QueryCache<br/>In-memory store + GC timers"]
        RR["RetryResolver<br/>Retries + Cancellation"]
    end

    API["Your Async Function<br/>REST, GraphQL, SQLite, or Future"]

    W1 --> OBS1
    W2 --> OBS2
    OBS1 <-->|"Deduplicated state"| QC
    OBS2 <-->|"Shared cache entry"| QC
    M1 -->|"invalidateQueries(['todos'])"| QC
    QC <--> RR
    RR <-->|"Single in-flight request"| API
```

### 1. A Shared `QueryCache` Addressed by `QueryKey`

In `fquery`, every query is stored in one central `QueryCache` (provided to your Flutter widget tree by `CacheProvider`) and addressed by a `QueryKey` — a structured list like `['todos']`, `['users', 42]`, or `['todos', {'status': 'open', 'page': 1}]`.

- **Single source of truth**: Any widget anywhere in your app requesting `['user', 'me']` reads from and writes to the exact same cache entry. Deep equality handles nested lists and maps automatically regardless of map key order.
- **Automatic deduplication**: If three widgets mount on the same frame and subscribe to `['todos']`, the first triggers the fetch (`query.isFetching == true`) and the other two attach to the exact same in-flight request. Only **one** network call executes.
- **Synchronized rebuilds**: Whenever data resolves, errors, is manually updated via `cache.setQueryData`, or is invalidated, every active widget subscribed to that key rebuilds automatically.

### 2. Two Separate Clocks: `staleDuration` vs. `cacheDuration`

A frequent source of confusion in caching is mixing up **freshness** with **memory retention**. `fquery` separates them cleanly using two independent durations on every query (configured globally on `DefaultQueryOptions` or overridden per query):

| Setting | Default | Question it answers |
| :--- | :--- | :--- |
| **`staleDuration`** | `Duration.zero` | *"How long after a successful fetch is this data considered up-to-date before we quietly refresh it in the background?"* |
| **`cacheDuration`** | `Duration(minutes: 5)` | *"Once zero widgets are viewing this query, how long do we keep it in RAM before garbage-collecting it?"* |

Here is what happens over a query's life:

```mermaid
flowchart TD
    A["1. First widget mounts ['todos']<br/>No cache entry yet"] --> B["Shows initial loading (isLoading: true)<br/>Fetches queryFn and caches result"]
    B --> C["2. Widget unmounts (user navigates away)<br/>0 active observers remain"]
    C --> D["cacheDuration GC timer starts (5m default)<br/>Data remains in memory"]
    D -->|"Re-mounts within 5m"| E{"Is cached data<br/>stale?"}
    E -->|"Fresh (within staleDuration)"| F["Returns cached data immediately<br/>0 network calls"]
    E -->|"Stale (default: Duration.zero)"| G["Shows cached data immediately (no spinner)<br/>Refetches quietly in background (isFetching: true)"]
    D -->|"5m passes with 0 observers"| H["QueryCache garbage-collects ['todos']<br/>Memory freed automatically"]
```

Because `cacheDuration` only starts ticking when **all** active observers detach — and cancels immediately if a widget re-attaches — active data is never swept out from under the UI, navigation back within 5 minutes is instantaneous, and forgotten searches or detail pages never leak memory. And if two widgets ask for different `cacheDuration` values on the same key, `QueryCache` keeps the longer lifetime.

### 3. `isLoading` vs. `isFetching` (Zero Spinner Flicker)

To eliminate white screens and jarring loading flickers during background refreshes, `QueryResult` separates **initial loading** from **network activity**:

- **`isLoading`**: `true` *only* on the very first load when no cached data exists yet (`status == QueryStatus.loading`). Use this for full-screen loading spinners or skeleton placeholders.
- **`isFetching`**: `true` *whenever* `queryFn` is running — including silent background refetches while cached `data` is already displayed. Use this for subtle progress bars or refresh indicators.
- **`isRefetchError`**: `true` when cached data exists from an earlier load, *and* a background refresh failed — letting you show a non-destructive toast or banner without erasing valid stale content.

### 4. Built-in Retries and Safe Lifecycle Cancellation

Network calls are wrapped in `RetryResolver`:

- **Configurable retries**: Failed requests automatically retry up to `retryCount` times (default: `3`) with `retryDelay` between attempts (default: `1.5s`), catching only exceptions matching your declared `TError` type so programming bugs (`TypeError`, `AssertionError`) fail fast instead of retrying.
- **Automatic cancellation & unmount safety**: When a widget unmounts or `enabled` changes to `false`, the observer detaches, cancels pending retry timers and periodic `refetchInterval` timers, dispatches `DispatchAction.cancelFetch`, and defers any cross-widget notifications safely past locked build/dispose frames — eliminating `setState() called after dispose()` and locked-tree rebuild errors.

### 5. First-Class Mutations, Rollbacks & Invalidation

Reading data (`Query`) is only half the story. Writing data (**Mutation**) is handled by `MutationObserver` / `MutationBuilder` / `useMutation`:

- **Concurrency guard**: Rejects duplicate submissions automatically while `isPending` is `true` (preventing accidental double-taps on a "Submit" button).
- **Optimistic UI with rollback**: `onMutate` lets you snapshot `cache.getQueryData(...)`, immediately write an optimistic change via `cache.setQueryData(...)`, and pass the snapshot as `context` to `onError` so a failed request cleanly rolls back the cache.
- **Prefix invalidation**: Inside `onSuccess` or `onSettled`, calling `cache.invalidateQueries(['todos'])` marks all queries starting with `['todos']` as invalidated — immediately refetching any active screens while flagging inactive cached queries to refresh on their next mount.

### 6. Built-in Primitives for Complex Async UIs

Once you learn the core pattern (`queryKey` + `queryFn`), the same mental model extends to advanced patterns without extra third-party glue:

- **Infinite Scroll & Pagination** (`InfiniteQueryBuilder` / `useInfiniteQuery` / `InfiniteQueryObserver`): Supports bi-directional paging (`getNextPageParam`, `getPreviousPageParam`), sequential refetching of all loaded pages without race conditions, and optional `maxPages` memory windowing.
- **Dynamic Parallel Queries** (`QueriesBuilder` / `useQueries` / `QueriesObserver`): Observe a variable list of queries in parallel while automatically reusing unchanged observers and disposing removed ones.
- **Global Fetch Indicators** (`IsFetchingBuilder` / `useIsFetching`): Reactively display a global progress indicator whenever `cache.isFetching > 0`.

## Choosing Your Integration Style

`fquery` works smoothly regardless of how you structure Flutter widgets:

| Style | Primitives | Extra Dependencies | Best For |
| :--- | :--- | :--- | :--- |
| **Declarative Widgets** | `QueryBuilder`, `MutationBuilder`, `InfiniteQueryBuilder`, `QueriesBuilder`, `IsFetchingBuilder` | None (`fquery` only) | Standard `StatelessWidget` / `StatefulWidget` codebases with zero extra packages |
| **Flutter Hooks** | `useQuery`, `useMutation`, `useInfiniteQuery`, `useQueries`, `useIsFetching` | `flutter_hooks` | Minimal boilerplate inside `HookWidget`s, similar to React/TanStack Query |
| **Core Dart Observers** | `QueryCache`, `QueryObserver`, `InfiniteQueryObserver`, `MutationObserver`, `QueriesObserver` | Pure Dart (`fquery_core`) | Pure Dart CLI/server apps, repository layers, or bridging custom architecture |

All three styles share the exact same `QueryCache` and rules — you can even mix hooks and builder widgets in the same app and they will seamlessly deduplicate requests and share cached state.

## Where to Go Next

- Ready to write your first query in 5 minutes? Head to **[Installation & Quickstart](/getting-started)**.
- Want to compare Flutter widgets and hooks side by side? Read **[Flutter Widgets & Hooks](/flutter/overview)**.
- Want to master keys, cache lifetime, and background refetching? Start with **[Query Keys](/core-concepts/query-keys)**, **[Query Cache](/core-concepts/query-cache)**, and **[Stale Time & Refetching](/guides/stale-time-and-refetching)**.
- Looking for exact types and options? Browse the **[API Reference](/api/)**.
