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
  {
    text: 'Background',
    items: [
      { text: 'Why State Management Exists', link: '/background/why-state-management' },
    ],
  },
]

const isGhPages = Boolean(process.env.GITHUB_PAGES || process.env.GITHUB_ACTIONS)
const base = isGhPages ? '/fquery/' : '/'
const SITE_ORIGIN = (process.env.SITE_URL || 'https://41y08h.github.io').replace(/\/+$/, '')
const CANONICAL_SITE_URL = `${SITE_ORIGIN}/fquery/`
const DEFAULT_DESCRIPTION =
  'Effortless, powerful async state management, caching, mutations, and pagination for Flutter & Dart.'
const OG_IMAGE_URL = `${CANONICAL_SITE_URL}og-image.png`

export default withMermaid(
  defineConfig({
    lang: 'en-US',
    title: 'fquery',
    titleTemplate: ':title — fquery',
    description: DEFAULT_DESCRIPTION,
    base,
    cleanUrls: true,
    lastUpdated: true,
    sitemap: {
      hostname: CANONICAL_SITE_URL,
      transformItems(items) {
        return items.filter((item) => !item.url.startsWith('live-app'))
      },
    },
    head: [
      ['meta', { name: 'theme-color', content: '#131a3a' }],
      ['meta', { name: 'color-scheme', content: 'light dark' }],
      ['link', { rel: 'icon', type: 'image/svg+xml', href: `${base}favicon.svg` }],
      ['link', { rel: 'icon', type: 'image/png', sizes: '32x32', href: `${base}favicon-32x32.png` }],
      ['link', { rel: 'apple-touch-icon', sizes: '180x180', href: `${base}apple-touch-icon.png` }],
      ['link', { rel: 'manifest', href: `${base}site.webmanifest` }],
      ['meta', { property: 'og:site_name', content: 'fquery' }],
      ['meta', { property: 'og:locale', content: 'en_US' }],
      ['meta', { property: 'og:image', content: OG_IMAGE_URL }],
      ['meta', { property: 'og:image:width', content: '1200' }],
      ['meta', { property: 'og:image:height', content: '630' }],
      ['meta', { property: 'og:image:type', content: 'image/png' }],
      [
        'meta',
        {
          property: 'og:image:alt',
          content: 'fquery — a powerful async state management solution for Flutter',
        },
      ],
      ['meta', { name: 'twitter:card', content: 'summary_large_image' }],
      ['meta', { name: 'twitter:image', content: OG_IMAGE_URL }],
      [
        'meta',
        {
          name: 'twitter:image:alt',
          content: 'fquery — a powerful async state management solution for Flutter',
        },
      ],
    ],
    transformPageData(pageData) {
      if (pageData.title && pageData.title.includes('<')) {
        pageData.title = pageData.title.replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').trim()
      }
    },
    transformHead({ pageData, title, description }) {
      const rel = pageData.relativePath
      if (rel === '404.md') {
        return [['meta', { name: 'robots', content: 'noindex, nofollow' }]]
      }

      const cleanPath = rel.replace(/(^|\/)index\.md$/, '$1').replace(/\.md$/, '')
      const canonicalUrl = `${CANONICAL_SITE_URL}${cleanPath}`
      const pageTitle = String(pageData.frontmatter.ogTitle || title || 'fquery')
      const pageDescription = String(
        pageData.frontmatter.description || pageData.description || description || DEFAULT_DESCRIPTION
      )
      const ogType = rel === 'index.md' ? 'website' : 'article'

      const headTags: any[] = [
        ['link', { rel: 'canonical', href: canonicalUrl }],
        ['meta', { property: 'og:type', content: ogType }],
        ['meta', { property: 'og:url', content: canonicalUrl }],
        ['meta', { property: 'og:title', content: pageTitle }],
        ['meta', { property: 'og:description', content: pageDescription }],
        ['meta', { name: 'twitter:title', content: pageTitle }],
        ['meta', { name: 'twitter:description', content: pageDescription }],
        ['meta', { name: 'twitter:url', content: canonicalUrl }],
      ]

      if (rel === 'index.md') {
        headTags.push([
          'script',
          { type: 'application/ld+json' },
          JSON.stringify({
            '@context': 'https://schema.org',
            '@type': 'SoftwareSourceCode',
            name: 'fquery',
            description: pageDescription,
            url: CANONICAL_SITE_URL,
            codeRepository: 'https://github.com/41y08h/fquery',
            programmingLanguage: 'Dart',
            runtimePlatform: 'Flutter',
            license: 'https://github.com/41y08h/fquery/blob/main/LICENSE',
          }),
        ])
      }

      return headTags
    },
    themeConfig: {
      nav: [
        { text: 'Docs', link: '/introduction' },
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
