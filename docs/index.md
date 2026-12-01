---
layout: home
title: "fquery — Async State Management & Caching for Flutter & Dart"
titleTemplate: false
description: "Effortlessly fetch, cache, and update asynchronous data in Flutter & Dart with QueryBuilder, Flutter Hooks, infinite queries, optimistic mutations, and DevTools."

hero:
  tagline: "Effortlessly fetch, cache, and update asynchronous data in Flutter. As easy as instantiating a sync variable."
  actions:
    - theme: brand
      text: Installation →
      link: /getting-started
    - theme: alt
      text: Why fquery?
      link: /introduction

features:
  - icon: ⚡
    title: As Easy as a Sync Variable
    details: "Manage server state, REST APIs, GraphQL, SQLite, or any Future effortlessly. Just provide a fetcher function and fquery handles state, caching, and lifecycle."
  - icon: 🧱
    title: Declarative Widgets & Hooks
    details: "Build reactive UIs using QueryBuilder, MutationBuilder, and InfiniteQueryBuilder widgets, or use Flutter Hooks (useQuery, useMutation)."
  - icon: ✍️
    title: Mutations & Side Effects
    details: "Perform create, update, and delete operations with built-in pending states, concurrency guards, error recovery, and seamless cache invalidation."
  - icon: 🔄
    title: Automatic Caching & GC
    details: "Unused cache entries are automatically garbage collected past their cache duration, keeping your app fast and memory-leak free while ensuring instant screen transitions."
  - icon: ⏱️
    title: Automatic revalidation of stale data
    details: "Serve cached data instantaneously upon navigation, while automatically re-validating in the background without UI flicker or annoying loading spinners."
  - icon: 📜
    title: Infinite Queries & Pagination
    details: "First-class bi-directional infinite scroll with initial, next, and previous page parameters, sequential page refetches, and page capping."
  - icon: 🛡️
    title: Optimistic Updates & Rollbacks
    details: "Update UI immediately when users take action, and seamlessly roll back state if the network mutation encounters an error."

  - icon: 🎯
    title: Request Deduplication
    details: "Multiple widgets requesting the same key simultaneously share a single in-flight network request. Say goodbye to duplicate backend calls."
  - icon: 🔁
    title: Smart Retries & Refetching
    details: "Built-in configurable retry delay and intervals, plus automatic refetch-on-mount triggers for mission-critical data synchronization."

---

<div style="text-align: center; margin: 2rem 0; display: flex; justify-content: center; align-items: center; gap: 8px; flex-wrap: wrap;">
  <a href="https://pub.dev/packages/fquery" target="_blank">
    <img src="https://img.shields.io/pub/v/fquery.svg?label=pub.dev&color=02569B" alt="Pub Version" />
  </a>
  <a href="https://pub.dev/packages/fquery/score" target="_blank">
    <img src="https://img.shields.io/pub/points/fquery?color=teal" alt="Pub Points" />
  </a>
  <a href="https://pub.dev/packages/fquery/score" target="_blank">
    <img src="https://img.shields.io/pub/dm/fquery?color=blue" alt="Pub Downloads" />
  </a>
  <a href="https://github.com/41y08h/fquery" target="_blank">
    <img src="https://img.shields.io/github/stars/41y08h/fquery?style=social" alt="GitHub Repo stars" />
  </a>
  <a href="https://discord.gg/udhkduc9sQ" target="_blank">
    <img src="https://img.shields.io/badge/Discord-Join%20Chat-5865F2?logo=discord&logoColor=white" alt="Discord Server" />
  </a>
</div>

## Try It Live

Test `fquery` right here in the live Flutter app or switch tabs to copy the complete runnable code — mount/unmount while fresh vs stale, invalidate manually, or open the built-in `FqueryDevtools` badge:

<FlutterLiveDemo
  demo="stale"
  title="Stale-While-Revalidate in Action"
  subtitle="Toggle staleDuration, unmount/remount the screen, or simulate a background refresh error."
  badge="Live App + Runnable Code"
>
<template #hook>

<<< @/runnable_examples/lib/stale_hooks.dart

</template>
<template #builder>

<<< @/runnable_examples/lib/stale_builder.dart

</template>
</FlutterLiveDemo>

<div style="text-align: right; margin-top: -0.5rem; margin-bottom: 1.5rem;">
  <a :href="withBase('/demos')">Open the full Interactive Playground (6 live Flutter demos + code) →</a>
</div>

## How It Works: See It in Action

If you've ever used `FutureBuilder` or written repetitive `isLoading`, `hasError`, and `setState` boilerplate just to fetch data from an API, **`fquery`** eliminates that completely.

You only need to provide two things:
1. **A Query Key** (`['todos']`) — A unique identifier used to cache and share data across any screen in your app.
2. **A Fetcher Function** (`api.getTodos`) — Any asynchronous function that returns a `Future`.

`fquery` automatically manages the entire lifecycle: tracking loading and error states, caching responses in memory, deduplicating identical network requests, and updating stale data in the background without UI flicker.

::: code-group

```dart [QueryBuilder]
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

class TodosWidget extends StatelessWidget {
  const TodosWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return QueryBuilder<List<Todo>, Exception>(
      options: QueryOptions(
        // 1. Identify & cache this data across your entire app
        queryKey: QueryKey(['todos']),
        // 2. Provide any async function that returns data
        queryFn: todosAPI.getAll,
        // 3. Serve cached data instantly while refreshing in the background
        staleDuration: const Duration(seconds: 30),
      ),
      // 4. Reactively build your UI based on query status
      builder: (context, todos) {
        if (todos.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (todos.isError) {
          return Center(child: Text('Error: ${todos.error}'));
        }

        // Fresh or cached data is immediately available!
        return ListView.builder(
          itemCount: todos.data!.length,
          itemBuilder: (context, index) => ListTile(
            title: Text(todos.data![index].title),
          ),
        );
      },
    );
  }
}
```

```dart [Hooks (useQuery)]
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fquery/fquery.dart';

class TodosPage extends HookWidget {
  const TodosPage({super.key});

  @override
  Widget build(BuildContext context) {
    // 1-line async state management: automatic caching, loading, errors & refetching
    final todos = useQuery<List<Todo>, Exception>(
      ['todos'],
      todosAPI.getAll,
      staleDuration: const Duration(seconds: 30),
    );

    if (todos.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (todos.isError) {
      return Center(child: Text('Error: ${todos.error}'));
    }

    return ListView.builder(
      itemCount: todos.data!.length,
      itemBuilder: (context, index) => ListTile(
        title: Text(todos.data![index].title),
      ),
    );
  }
}
```

:::

<div id="why-fquery"></div>

## Why Choose `fquery`?

In Flutter, managing asynchronous data often leads to boilerplates of `FutureBuilder`, custom state machines, complex store setups, and fragile manual cache stores. `fquery` changes that entirely.

| Feature | Traditional Flutter Approaches | With `fquery` |
| :--- | :--- | :--- |
| **Boilerplate** | Tedious `isLoading`, `hasError`, `data` logic across every screen | **Zero boilerplate** — fully managed reactive state |
| **Caching** | Manual singletons, SQLite caches, or custom state machines | **Automatic in-memory cache** with configurable stale time |
| **Duplicate Requests** | Multiple widgets simultaneously request the same API endpoint | **Automatic deduplication** into a single in-flight network call |
| **Screen Transitions** | White loading screens or spinners on every page revisit | **Stale-while-revalidate** — instant display from cache |
| **Memory Management** | High risk of memory leaks from stale stream subscriptions | **Reference-counted GC** automatically purges unused queries |
| **Optimistic UI** | Complex rollback logic and manual snapshot coordination | **Native `onMutate` rollback context** built into every mutation |
| **Infinite Lists** | Fragile scroll listeners, manual page index math | **First-class `InfiniteQueryBuilder`** with bi-directional pagination |

## Quickstart in 3 Steps

### 1. Add `fquery` to your project

Add the dependency to your `pubspec.yaml`:

```bash
flutter pub add fquery
```

### 2. Wrap your application with `CacheProvider`

Place `CacheProvider` near the root of your widget tree:

```dart
import 'package:flutter/material.dart';
import 'package:fquery/fquery.dart';

final queryCache = QueryCache();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: const MyApp(),
    ),
  );
}
```

### 3. Fetch and display data anywhere

Use `QueryBuilder` to reactively render your asynchronous data:

```dart
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return QueryBuilder<User, Exception>(
      options: QueryOptions(
        queryKey: QueryKey(['user', 'me']),
        queryFn: api.getProfile,
      ),
      builder: (context, query) {
        if (query.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (query.isError) {
          return Center(child: Text('Error: ${query.error}'));
        }

        return Text('Welcome, ${query.data!.name}!');
      },
    );
  }
}
```

If you use `flutter_hooks`, you can also use `useQuery`:

```dart
class ProfilePage extends HookWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = useQuery(['user', 'me'], api.getProfile);

    if (user.isLoading) return const CircularProgressIndicator();
    if (user.isError) return Text('Error: ${user.error}');

    return Text('Welcome, ${user.data!.name}!');
  }
}
```

---

<script setup>
import { withBase } from 'vitepress'
</script>

<div style="display: flex; gap: 1rem; justify-content: center; margin: 3rem 0; flex-wrap: wrap;">
  <a :href="withBase('/getting-started')" class="VPButton medium brand" style="text-decoration: none">Get Started in 5 Minutes →</a>
  <a :href="withBase('/core-concepts/query-cache')" class="VPButton medium alt" style="text-decoration: none">Explore Core Concepts</a>
  <a :href="withBase('/api/')" class="VPButton medium alt" style="text-decoration: none">API Reference</a>
</div>
