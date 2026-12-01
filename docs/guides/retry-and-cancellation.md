---
description: "Configure exponential or custom retry backoff and safe mid-flight cancellation via RetryResolver when observers disable or dispose."
---

# Retry Backoff & Cancellation

Network operations can fail intermittently due to temporary outages, rate limits, or packet drops. `fquery_core` provides automatic retries and cancellation management via `RetryResolver`.

## Try It Live

Trigger transient failures in the live Flutter app and toggle **Observer enabled** mid-retry to watch `RetryResolver` abort safely:

<FlutterLiveDemo
  demo="retry"
  title="RetryResolver & Mid-Flight Cancellation"
  subtitle="Retries temporary errors automatically and cancels pending backoff timers when disabled."
  badge="Live App + Runnable Code"
>
<template #hook>

<<< @/runnable_examples/lib/retry_hooks.dart

</template>
<template #builder>

<<< @/runnable_examples/lib/retry_builder.dart

</template>
</FlutterLiveDemo>

## Automatic Retries

When configuring a query or mutation:
- **`retryCount`**: Number of times to retry after initial failure (defaults to `3`).
- **`retryDelay`**: Duration to wait between attempts (defaults to `1.5s`).

```dart
final observer = QueryObserver<User, SocketException>(
  cache: cache,
  queryKey: QueryKey(['profile']),
  queryFn: fetchUserProfile,
  retryCount: 3,
  retryDelay: Duration(seconds: 2),
);
```

### Typed Error Catching
`fquery_core` catches errors matching the specified `TError` type. If an unexpected error is thrown (e.g. an unhandled assertion or syntax error), the resolver halts retries immediately to avoid masking bugs.

## Cancellation & Resource Management

When an observer is disabled or disposed while a request is in flight:

```dart
// Toggling enabled to false cancels in-flight requests and refetch timers
observer.updateOptions(
  QueryOptions(
    queryKey: observer.queryKey,
    queryFn: observer.queryFn,
    enabled: false,
  ),
);

// Disposing completely detaches observer and cancels in-flight resolvers
observer.dispose();
```

When cancelled:
- `RetryResolver` immediately halts its retry loop.
- Any pending delay timer is cancelled.
- The cache transitions via `DispatchAction.cancelFetch`, preventing lingering or stale responses from overwriting newer data.
