# fquery_devtools

In-app DevTools overlay and query cache inspector for [`fquery`](https://pub.dev/packages/fquery).

## Features

- Floating toggle badge showing live query and active-fetch counts.
- Resizable inspector drawer compatible with `MaterialApp`, `CupertinoApp`, and `WidgetsApp`.
- Query list with live status badges (`fetching`, `fresh`, `stale`, `inactive`, `error`, `paused`), status filter chips, and key search.
- Query details view with observer counts, timestamps, `staleDuration` / `cacheDuration`, GC status, error details, and an expandable/collapsible data tree explorer with JSON copy support.

## Usage

Wrap your app inside `FqueryDevtools`:

```dart
import 'package:flutter/widgets.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_devtools/fquery_devtools.dart';

final queryCache = QueryCache();

void main() {
  runApp(
    CacheProvider(
      cache: queryCache,
      child: FqueryDevtools(
        child: MyApp(),
      ),
    ),
  );
}
```
