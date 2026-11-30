import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { defineConfig } from 'vitepress'
import { withMermaid } from 'vitepress-plugin-mermaid'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const apiSidebarPath = path.join(__dirname, 'api-sidebar.json')
const apiSidebar = fs.existsSync(apiSidebarPath)
  ? JSON.parse(fs.readFileSync(apiSidebarPath, 'utf8'))
  : {}

const guideSidebar = [
  {
    text: 'Getting Started',
    items: [
      { text: 'Introduction', link: '/introduction' },
      { text: 'Installation & Quickstart', link: '/getting-started' },
      { text: 'Live Demos', link: '/demos' },
      { text: 'Flutter Widgets & Hooks', link: '/flutter/overview' },
    ],
  },
  {
    text: 'Core Concepts',
    items: [
      { text: 'Query Cache', link: '/core-concepts/query-cache' },
      { text: 'Query Keys', link: '/core-concepts/query-keys' },
      { text: 'Query Observer', link: '/core-concepts/query-observer' },
      { text: 'Infinite Queries', link: '/core-concepts/infinite-queries' },
      { text: 'Mutations', link: '/core-concepts/mutations' },
      { text: 'Parallel Queries', link: '/core-concepts/queries-observer' },
    ],
  },
  {
    text: 'Guides & Best Practices',
    items: [
      { text: 'Caching & Garbage Collection', link: '/guides/caching-and-gc' },
      { text: 'Stale Time & Refetching', link: '/guides/stale-time-and-refetching' },
      { text: 'Invalidation & Manual Updates', link: '/guides/invalidation-and-manual-updates' },
      { text: 'Optimistic Updates', link: '/guides/optimistic-updates' },
      { text: 'Retry Backoff & Cancellation', link: '/guides/retry-and-cancellation' },
    ],
  },
  {
    text: 'API Reference',
    items: [
      { text: 'Overview', link: '/api/' },
      { text: 'fquery (Flutter)', link: '/api/fquery/' },
      { text: 'fquery_core (Dart)', link: '/api/fquery_core/' },
    ],
  },
]

export default withMermaid(
  defineConfig({
    title: 'fquery',
    description: 'Effortless, powerful async state management and caching for Flutter & Dart',
    base: (process.env.GITHUB_PAGES || process.env.GITHUB_ACTIONS) ? '/fquery/' : '/',
    cleanUrls: true,
    themeConfig: {
      nav: [
        { text: 'Guide', link: '/getting-started' },
        { text: 'Live Demos', link: '/demos' },
        { text: 'Core Concepts', link: '/core-concepts/query-cache' },
        { text: 'Flutter Integration', link: '/flutter/overview' },
        { text: 'Deep Dives', link: '/guides/caching-and-gc' },
        {
          text: 'API Reference',
          items: [
            { text: 'Overview', link: '/api/' },
            { text: 'fquery (Flutter)', link: '/api/fquery/' },
            { text: 'fquery_core (Dart)', link: '/api/fquery_core/' },
          ],
        },
        { text: 'pub.dev', link: 'https://pub.dev/packages/fquery' },
      ],
      sidebar: {
        ...apiSidebar,
        '/': guideSidebar,
      },
      socialLinks: [
        { icon: 'github', link: 'https://github.com/41y08h/fquery' },
        { icon: 'discord', link: 'https://discord.gg/udhkduc9sQ' },
      ],
      search: {
        provider: 'local',
      },
      footer: {
        message: 'Developed under the supervision of Prof. Ilu',
        copyright: 'Copyright © 2022-present Piyush and contributors',
      },
    },
    mermaid: {
      fontFamily: "'Inter', ui-sans-serif, system-ui, -apple-system, sans-serif",
      fontSize: 15,
      htmlLabels: true,
      themeCSS: '.nodeLabel p, .edgeLabel p { margin: 0; line-height: 1.5; }',
      themeVariables: {
        fontFamily: "'Inter', ui-sans-serif, system-ui, -apple-system, sans-serif",
        fontSize: '15px',
      },
      flowchart: {
        useMaxWidth: false,
        diagramPadding: 20,
        nodeSpacing: 45,
        rankSpacing: 55,
        padding: 20,
        wrappingWidth: 260,
        subGraphTitleMargin: {
          top: 8,
          bottom: 12,
        },
      },
      sequence: {
        useMaxWidth: false,
      },
      state: {
        useMaxWidth: false,
      },
      class: {
        useMaxWidth: false,
      },
      er: {
        useMaxWidth: false,
      },
    },
    vite: {
      optimizeDeps: {
        include: ['mermaid', 'fastdom'],
      },
    },
  })
)
