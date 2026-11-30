<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, useSlots } from 'vue'
import { withBase } from 'vitepress'

const props = withDefaults(
  defineProps<{
    demo: 'stale' | 'optimistic' | 'dependent' | 'infinite' | 'gc' | 'retry'
    title: string
    subtitle?: string
    badge?: string
  }>(),
  {
    subtitle: '',
    badge: '',
  }
)

const slots = useSlots()

const tabs = computed(() => {
  const list: Array<{ key: string; label: string }> = [
    { key: 'app', label: 'Live Demo' },
  ]
  if (slots.hook) list.push({ key: 'hook', label: 'Flutter Hooks' })
  if (slots.builder) list.push({ key: 'builder', label: 'Widget Builder' })
  if (slots.core) list.push({ key: 'core', label: 'Dart Core' })
  if (!slots.hook && !slots.builder && !slots.core && slots.default) {
    list.push({ key: 'default', label: 'Code' })
  }
  return list
})

const activeTab = ref<string>('app')
const containerRef = ref<HTMLElement | null>(null)
const isInView = ref(false)
const reloadNonce = ref(0)
const bundleMissing = ref(false)

const appBaseHref = computed(() => withBase('/live-app/index.html'))
const iframeSrc = computed(
  () => `${appBaseHref.value}?v=${reloadNonce.value}#/${props.demo}`
)

let observer: IntersectionObserver | null = null

async function checkFlutterBundle() {
  try {
    const res = await fetch(appBaseHref.value, { method: 'HEAD' })
    bundleMissing.value = !res.ok
  } catch {
    bundleMissing.value = true
  }
}

onMounted(() => {
  checkFlutterBundle()

  if ('IntersectionObserver' in window && containerRef.value) {
    observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) {
          isInView.value = true
          observer?.disconnect()
          observer = null
        }
      },
      { rootMargin: '250px' }
    )
    observer.observe(containerRef.value)
  } else {
    isInView.value = true
  }
})

onUnmounted(() => {
  observer?.disconnect()
})

function reloadApp() {
  reloadNonce.value += 1
  isInView.value = true
  activeTab.value = 'app'
  checkFlutterBundle()
}
</script>

<template>
  <div ref="containerRef" class="fq-split-card">
    <div class="fq-split-header">
      <div class="fq-demo-title-wrap">
        <div class="fq-demo-title">
          <span>{{ title }}</span>
          <span v-if="badge" class="fq-demo-badge">{{ badge }}</span>
        </div>
        <div v-if="subtitle" class="fq-demo-subtitle">{{ subtitle }}</div>
      </div>

      <div class="fq-demo-toolbar">
        <button class="fq-btn" @click="reloadApp">↻ Reset</button>
        <a
          :href="iframeSrc"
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
          v-for="tab in tabs"
          :key="tab.key"
          class="fq-tab"
          :class="{ active: activeTab === tab.key }"
          @click="activeTab = tab.key"
        >
          {{ tab.label }}
        </button>
      </div>
    </div>

    <div v-show="activeTab === 'app'" class="fq-app-stage">
      <div class="fq-demo-frame">
        <div v-if="bundleMissing" class="fq-phone-placeholder">
          <span>Flutter Web demo bundle not found.</span>
          <code>npm run docs:live-app</code>
        </div>
        <div v-else-if="!isInView" class="fq-phone-placeholder">
          <span class="fq-spinner" />
          <span>Loading Flutter demo...</span>
          <button class="fq-btn fq-btn-primary" @click="isInView = true">
            Load Demo
          </button>
        </div>
        <iframe
          v-else
          :key="iframeSrc"
          :src="iframeSrc"
          class="fq-phone-iframe"
          title="Live Flutter fquery demo"
          loading="lazy"
        />
      </div>
      <div class="fq-app-hint">
        Tap the floating <strong>fquery</strong> badge inside the demo to open DevTools.
      </div>
    </div>

    <div v-if="activeTab !== 'app'" class="fq-code-stage">
      <div class="fq-code-note">
        Ready-to-run <code>lib/main.dart</code> — run <code>flutter pub add fquery{{ activeTab === 'hook' ? ' flutter_hooks' : '' }}</code> and paste directly.
      </div>
      <slot v-if="activeTab === 'hook'" name="hook" />
      <slot v-else-if="activeTab === 'builder'" name="builder" />
      <slot v-else-if="activeTab === 'core'" name="core" />
      <slot v-else />
    </div>
  </div>
</template>
