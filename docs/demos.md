---
description: "Interactive Flutter Web playground for fquery: run stale-while-revalidate, optimistic updates, dependent queries, pagination, GC, and retry demos with DevTools."
---

# Interactive Playground

Run **real Flutter + `fquery` widgets** in your browser and copy complete, self-contained `main.dart` apps to run locally. Tap the floating **`fquery` badge** inside the live demo anytime to open DevTools.

<FlutterPlayground>
<template #stale-hook>

<<< @/runnable_examples/lib/stale_hooks.dart

</template>
<template #stale-builder>

<<< @/runnable_examples/lib/stale_builder.dart

</template>
<template #optimistic-hook>

<<< @/runnable_examples/lib/optimistic_hooks.dart

</template>
<template #optimistic-builder>

<<< @/runnable_examples/lib/optimistic_builder.dart

</template>
<template #dependent-hook>

<<< @/runnable_examples/lib/dependent_hooks.dart

</template>
<template #dependent-builder>

<<< @/runnable_examples/lib/dependent_builder.dart

</template>
<template #infinite-hook>

<<< @/runnable_examples/lib/infinite_hooks.dart

</template>
<template #infinite-builder>

<<< @/runnable_examples/lib/infinite_builder.dart

</template>
<template #gc-hook>

<<< @/runnable_examples/lib/gc_hooks.dart

</template>
<template #gc-builder>

<<< @/runnable_examples/lib/gc_builder.dart

</template>
<template #retry-hook>

<<< @/runnable_examples/lib/retry_hooks.dart

</template>
<template #retry-builder>

<<< @/runnable_examples/lib/retry_builder.dart

</template>
</FlutterPlayground>
