<script setup lang="ts">
import { computed, onMounted, ref, useSlots } from 'vue'
import { withBase } from 'vitepress'

type DemoKey = 'stale' | 'optimistic' | 'dependent' | 'infinite' | 'gc' | 'retry'
type ViewTab = 'app' | 'hook' | 'builder'

const scenarios: Array<{
  key: DemoKey
  label: string
  guideLink: string
  guideText: string
  summary: string
}> = [
  {
    key: 'stale',
    label: '1. Stale-While-Revalidate',
    guideLink: '/guides/stale-time-and-refetching',
    guideText: 'Stale Time & Refetching',
    summary: 'Compare instant fresh cache hits vs silent background updates.',
  },
  {
    key: 'optimistic',
    label: '2. Optimistic Rollback',
    guideLink: '/guides/optimistic-updates',
    guideText: 'Optimistic Updates',
    summary: 'Update the UI instantaneously and automatically roll back on server failure.',
  },
  {
    key: 'dependent',
    label: '3. Dedupe & Dependent',
    guideLink: '/core-concepts/query-observer',
    guideText: 'Query Observer',
    summary: 'Coalesce parallel observers and gate downstream queries with enabled.',
  },
  {
    key: 'infinite',
    label: '4. Infinite Scroll',
    guideLink: '/core-concepts/infinite-queries',
    guideText: 'Infinite Queries',
    summary: 'Page backward and forward with a bounded maxPages memory window.',
  },
  {
    key: 'gc',
    label: '5. Garbage Collection',
    guideLink: '/guides/caching-and-gc',
    guideText: 'Caching & GC',
    summary: 'Watch reference-counted cacheDuration timers retain or purge entries.',
  },
  {
    key: 'retry',
    label: '6. Retry & Cancel',
    guideLink: '/guides/retry-and-cancellation',
    guideText: 'Retry & Cancellation',
    summary: 'Observe automatic retries recover and cancel cleanly when disabled.',
  },
]

const slots = useSlots()
const activeScenario = ref<DemoKey>('stale')
const activeTab = ref<ViewTab>('app')
const bundleMissing = ref(false)
const reloadNonce = ref(0)
const iframeRef = ref<HTMLIFrameElement | null>(null)

const currentInfo = computed(
  () => scenarios.find((s) => s.key === activeScenario.value) ?? scenarios[0]
)

const hasHookSlot = computed(() => Boolean(slots[`${activeScenario.value}-hook`]))
const hasBuilderSlot = computed(() => Boolean(slots[`${activeScenario.value}-builder`]))

const resolvedTab = computed<ViewTab>(() => {
  if (activeTab.value === 'app') return 'app'
  if (activeTab.value === 'hook' && hasHookSlot.value) return 'hook'
  if (activeTab.value === 'builder' && hasBuilderSlot.value) return 'builder'
  if (hasHookSlot.value) return 'hook'
  if (hasBuilderSlot.value) return 'builder'
  return 'app'
})

const activeCodeSlotName = computed(() => {
  if (resolvedTab.value === 'hook') return `${activeScenario.value}-hook`
  return `${activeScenario.value}-builder`
})

const appBaseHref = computed(() => withBase('/live-app/index.html'))
const initialIframeSrc = ref('')

async function checkBundle() {
  try {
    const res = await fetch(appBaseHref.value, { method: 'HEAD' })
    bundleMissing.value = !res.ok
  } catch {
    bundleMissing.value = true
  }
}

onMounted(() => {
  initialIframeSrc.value = `${appBaseHref.value}?v=${reloadNonce.value}#/${activeScenario.value}`
  checkBundle()
})

function selectScenario(key: DemoKey) {
  activeScenario.value = key
  const frame = iframeRef.value
  if (frame?.contentWindow) {
    try {
      frame.contentWindow.location.hash = `#/${key}`
      return
    } catch {
      // Fallback to reloading iframe src if cross-origin prevents hash assignment.
    }
  }
  initialIframeSrc.value = `${appBaseHref.value}?v=${reloadNonce.value}#/${key}`
}

function reloadIframe() {
  reloadNonce.value += 1
  initialIframeSrc.value = `${appBaseHref.value}?v=${reloadNonce.value}#/${activeScenario.value}`
  activeTab.value = 'app'
  checkBundle()
}
</script>

<template>
  <div class="fq-split-card">
    <div class="fq-playground-nav">
      <button
        v-for="item in scenarios"
        :key="item.key"
        class="fq-btn"
        :class="{ 'fq-btn-primary': activeScenario === item.key }"
        @click="selectScenario(item.key)"
      >
        {{ item.label }}
      </button>
    </div>

    <div class="fq-split-header">
      <div class="fq-demo-title-wrap">
        <div class="fq-demo-title">
          <span>{{ currentInfo.label }}</span>
        </div>
        <div class="fq-demo-subtitle">{{ currentInfo.summary }}</div>
      </div>

      <div class="fq-demo-toolbar">
        <a
          :href="withBase(currentInfo.guideLink)"
          class="fq-btn"
          style="text-decoration: none"
        >
          {{ currentInfo.guideText }} Guide →
        </a>
        <button class="fq-btn" @click="reloadIframe">↻ Reset</button>
        <a
          v-if="!bundleMissing && initialIframeSrc"
          :href="initialIframeSrc"
          target="_blank"
          rel="noopener"
          class="fq-btn"
          style="text-decoration: none"
        >
          Open ↗
        </a>
      </div>
    </div>

    <div class="fq-tabbar-row">
      <div class="fq-tabs">
        <button
          class="fq-tab"
          :class="{ active: resolvedTab === 'app' }"
          @click="activeTab = 'app'"
        >
          Live Demo
        </button>
        <button
          v-if="hasHookSlot"
          class="fq-tab"
          :class="{ active: resolvedTab === 'hook' }"
          @click="activeTab = 'hook'"
        >
          Flutter Hooks
        </button>
        <button
          v-if="hasBuilderSlot"
          class="fq-tab"
          :class="{ active: resolvedTab === 'builder' }"
          @click="activeTab = 'builder'"
        >
          Widget Builder
        </button>
      </div>
    </div>

    <div v-show="resolvedTab === 'app'" class="fq-app-stage">
      <div class="fq-demo-frame fq-demo-frame-tall">
        <div v-if="bundleMissing" class="fq-phone-placeholder">
          <span>Flutter Web demo bundle not found.</span>
          <code>npm run docs:live-app</code>
        </div>
        <div v-else-if="!initialIframeSrc" class="fq-phone-placeholder">
          <span class="fq-spinner" />
          <span>Loading Flutter demo...</span>
        </div>
        <iframe
          v-else
          ref="iframeRef"
          :key="reloadNonce"
          :src="initialIframeSrc"
          class="fq-phone-iframe"
          title="fquery interactive Flutter demo"
        />
      </div>
      <div class="fq-app-hint">
        Tap the floating <strong>fquery</strong> badge inside the demo to inspect live cache state and timeline events.
      </div>
    </div>

    <div v-if="resolvedTab !== 'app'" class="fq-code-stage">
      <div class="fq-code-note">
        Ready-to-run <code>lib/main.dart</code> — run <code>flutter pub add fquery{{ resolvedTab === 'hook' ? ' flutter_hooks' : '' }}</code> and paste directly.
      </div>
      <slot :name="activeCodeSlotName" />
    </div>
  </div>
</template>
