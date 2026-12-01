import { execSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { parse } from 'node-html-parser'

const __filename = fileURLToPath(import.meta.url)
const __dirname = path.dirname(__filename)
const DOCS_DIR = path.resolve(__dirname, '..')
const ROOT_DIR = path.resolve(DOCS_DIR, '..')
const API_OUT_DIR = path.join(DOCS_DIR, 'api')
const SIDEBAR_OUT_PATH = path.join(DOCS_DIR, '.vitepress', 'api-sidebar.json')

const PACKAGES = [
  {
    name: 'fquery',
    title: 'fquery (Flutter)',
    libraryName: 'fquery',
    pkgDir: path.join(ROOT_DIR, 'packages', 'fquery'),
    tagline:
      'Flutter widgets, hooks, and context providers for declarative async state management. Re-exports `fquery_core`.',
  },
  {
    name: 'fquery_core',
    title: 'fquery_core (Dart)',
    libraryName: 'fquery_core',
    pkgDir: path.join(ROOT_DIR, 'packages', 'fquery_core'),
    tagline:
      'Framework-agnostic Dart core primitives: cache, observers, pagination, retries, and mutations.',
  },
]

const HTML_PARSE_OPTS = {
  blockTextElements: {
    script: true,
    noscript: true,
    style: true,
  },
}

const args = new Set(process.argv.slice(2))

const SKIP_METHOD_NAMES = new Set([
  'createState',
  'updateShouldNotify',
  'toString',
  'noSuchMethod',
  'copyWith',
])

const SKIP_PROPERTY_NAMES = new Set([
  'hashCode',
  'runtimeType',
  'copyWith',
])
const fromExisting = args.has('--from-existing')

function ensureDartdocActivated() {
  try {
    const list = execSync('dart pub global list', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] })
    if (/^dartdoc\b/m.test(list)) return true
  } catch {
    return false
  }
  return false
}

function runDartdoc(pkg) {
  const docApiDir = path.join(pkg.pkgDir, 'doc', 'api')
  fs.rmSync(docApiDir, { recursive: true, force: true })

  const useGlobalDartdoc = ensureDartdocActivated()
  const cmd = useGlobalDartdoc ? 'dart pub global run dartdoc' : 'dart doc'

  console.log(`\n[docs:api] Generating dartdoc for ${pkg.name} using "${cmd}"...`)
  try {
    execSync(cmd, { cwd: pkg.pkgDir, stdio: 'inherit' })
  } catch (err) {
    if (!useGlobalDartdoc) {
      console.warn(
        `[docs:api] "dart doc" failed for ${pkg.name}; activating standalone dartdoc to retry...`
      )
      execSync('dart pub global activate dartdoc', { stdio: 'inherit' })
      fs.rmSync(docApiDir, { recursive: true, force: true })
      execSync('dart pub global run dartdoc', { cwd: pkg.pkgDir, stdio: 'inherit' })
    } else {
      throw err
    }
  }
}

function decodeHtml(str) {
  return str
    .replace(/&#x([0-9a-fA-F]+);/g, (_, hex) => String.fromCodePoint(parseInt(hex, 16)))
    .replace(/&#(\d+);/g, (_, dec) => String.fromCodePoint(parseInt(dec, 10)))
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&')
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&nbsp;/g, ' ')
}

function escapeVueInText(str) {
  // Escape angle brackets & mustache tokens outside code blocks so Vue's SFC template compiler
  // does not interpret Dart generics (e.g. <TData, TError>) as HTML/Vue components.
  return str
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/\{\{/g, '&#123;&#123;')
}

function slugifyAnchor(str) {
  return str
    .toLowerCase()
    .trim()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '') || 'member'
}

/**
 * Extracts readable formatted Dart signature text from a dartdoc `<section class="multi-line-signature">`
 * or `<dt>` inline signature element.
 */
function formatSignatureFromMultiLine(el) {
  if (!el) return ''

  function renderNode(node, indentLevel = 0) {
    if (node.nodeType === 3) {
      return decodeHtml(node.rawText)
        .replace(/[\r\n]+/g, ' ')
        .replace(/[ \t]{2,}/g, ' ')
    }
    if (node.nodeType !== 1) return ''

    const tag = node.tagName.toLowerCase()
    const cls = node.getAttribute('class') || ''

    if (tag === 'wbr') return ''
    if (cls.includes('features')) return ''
    if (tag === 'div' || tag === 'section') {
      let inner = ''
      for (const child of node.childNodes) inner += renderNode(child, indentLevel)
      return inner
    }

    if (tag === 'ol' && cls.includes('parameter-list')) {
      const isSingleLine = cls.includes('single-line')
      const items = node.childNodes.filter((c) => c.nodeType === 1 && c.tagName.toLowerCase() === 'li')
      if (isSingleLine) {
        return items
          .map((li) => renderNode(li, indentLevel).trim())
          .filter(Boolean)
          .join(' ')
      }
      if (items.length === 0) return ''
      const pad = '  '.repeat(indentLevel + 1)
      const closePad = '  '.repeat(indentLevel)
      const rendered = items.map((li) => pad + renderNode(li, indentLevel + 1).trim()).filter(Boolean)
      return '\n' + rendered.join('\n') + '\n' + closePad
    }

    let out = ''
    for (const child of node.childNodes) {
      out += renderNode(child, indentLevel)
    }
    return out
  }

  let raw = renderNode(el, 0)
  // Normalize whitespace per line without destroying intentional multi-line indentation
  const lines = raw
    .split('\n')
    .map((line) => line.replace(/[ \t]{2,}/g, (m, offset) => (offset === 0 ? m : ' ')).trimEnd())
    .filter((line, idx, arr) => !(line.trim() === '' && (idx === 0 || idx === arr.length - 1)))

  let joined = lines.join('\n').trim()
  joined = joined
    .replace(/[ \t]+([,)])/g, '$1')
    .replace(/\([ \t]+/g, '(')
    .replace(/\{[ \t]+/g, '{')
    .replace(/<[ \t]+/g, '<')
    .replace(/[ \t]+>/g, '>')
    .replace(/@override[ \t]+/g, '@override\n')
    .replace(/@optionalTypeArgs[ \t]+/g, '@optionalTypeArgs\n')
    .replace(/(\))\s*\n\s*(?=\))/g, '$1')
  return joined
}

/**
 * Formats summary signature from a `<dt>` element (used for inherited members or fallback).
 */
function formatSummarySignature(dtEl) {
  if (!dtEl) return ''
  const sigEl = dtEl.querySelector('.signature')
  const nameEl = dtEl.querySelector('.name')
  const name = nameEl ? decodeHtml(nameEl.textContent).replace(/\s+/g, ' ').trim() : ''
  if (!sigEl) return name
  const sigText = decodeHtml(sigEl.textContent).replace(/\s+/g, ' ').trim()
  return `${name}${sigText.startsWith('(') || sigText.startsWith('<') ? '' : ' '}${sigText}`.trim()
}

/**
 * Converts a dartdoc HTML fragment (`<section class="desc markdown">` or `<dd>`) to VitePress Markdown.
 */
function htmlToMarkdown(el, resolveHref) {
  if (!el) return ''

  function convert(node, ctx = { listDepth: 0, inPre: false, inCode: false }) {
    if (node.nodeType === 3) {
      const text = decodeHtml(node.rawText)
      if (ctx.inPre || ctx.inCode) return text
      return escapeVueInText(text.replace(/\r?\n/g, ' ').replace(/[ \t]{2,}/g, ' '))
    }
    if (node.nodeType !== 1) return ''

    const tag = node.tagName.toLowerCase()
    const cls = node.getAttribute('class') || ''

    if (tag === 'wbr') return ''
    if (cls.includes('features') || cls.includes('from-extension') || cls.includes('constructor-modifier')) {
      return ''
    }
    if (tag === 'br') return ctx.inPre ? '\n' : '  \n'

    if (tag === 'pre') {
      const codeEl = node.querySelector('code')
      const codeCls = (codeEl?.getAttribute('class') || cls || '').toLowerCase()
      const langMatch = codeCls.match(/language-([a-z0-9_-]+)/)
      const lang = langMatch ? langMatch[1] : 'dart'
      const rawCode = decodeHtml((codeEl || node).textContent).replace(/\n+$/, '')
      return `\n\n\`\`\`${lang}\n${rawCode}\n\`\`\`\n\n`
    }

    if (tag === 'code') {
      if (ctx.inPre) {
        return decodeHtml(node.textContent)
      }
      const codeText = decodeHtml(node.textContent).replace(/\s+/g, ' ').trim()
      if (!codeText) return ''
      if (codeText.includes('`')) {
        return `\`\` ${codeText} \`\``
      }
      return `\`${codeText}\``
    }

    if (tag === 'a') {
      const href = node.getAttribute('href') || ''
      const resolved = resolveHref(href)
      const innerCode = node.querySelector('code')
      let label = ''
      for (const c of node.childNodes) {
        label += convert(c, { ...ctx, inCode: ctx.inCode || Boolean(innerCode) })
      }
      label = label.trim()
      if (!label) return ''
      if (!resolved) return label
      return `[${label}](${resolved})`
    }

    if (tag === 'strong' || tag === 'b') {
      const inner = childrenText(node, ctx).trim()
      return inner ? `**${inner}**` : ''
    }

    if (tag === 'em' || tag === 'i') {
      const inner = childrenText(node, ctx).trim()
      return inner ? `*${inner}*` : ''
    }

    if (tag === 'h2' || tag === 'h3' || tag === 'h4') {
      const level = '#'.repeat(Number(tag[1]))
      const inner = childrenText(node, ctx).trim()
      return inner ? `\n\n${level} ${inner}\n\n` : ''
    }

    if (tag === 'p') {
      const inner = childrenText(node, ctx).trim()
      return inner ? `\n\n${inner}\n\n` : ''
    }

    if (tag === 'ul' || tag === 'ol') {
      const ordered = tag === 'ol'
      const items = node.childNodes.filter((c) => c.nodeType === 1 && c.tagName.toLowerCase() === 'li')
      const indent = '  '.repeat(ctx.listDepth)
      const lines = items.map((li, i) => {
        const prefix = ordered ? `${i + 1}. ` : '- '
        let itemText = ''
        for (const c of li.childNodes) {
          itemText += convert(c, { ...ctx, listDepth: ctx.listDepth + 1 })
        }
        // Separate nested list cleanly while keeping leading paragraph tight
        const normalized = itemText
          .replace(/\n{3,}/g, '\n\n')
          .trim()
          .replace(/\n\n(- |\d+\. )/g, '\n$1')
        return `${indent}${prefix}${normalized}`
      })
      const block = lines.join('\n')
      return ctx.listDepth === 0 ? `\n\n${block}\n\n` : `\n${block}`
    }

    if (tag === 'li') {
      return childrenText(node, ctx).trim()
    }

    return childrenText(node, ctx)
  }

  function childrenText(node, ctx) {
    let out = ''
    for (const c of node.childNodes) {
      out += convert(c, ctx)
    }
    return out
  }

  return convert(el)
    .replace(/\n{3,}/g, '\n\n')
    .replace(/[ \t]+\n/g, '\n')
    .trim()
}

function buildLinkResolver(pkgName, symbolMap, memberHrefToAnchor) {
  return function resolveHref(href) {
    if (!href) return ''
    if (/^https?:\/\//i.test(href)) return href
    if (href.startsWith('#')) return `#${slugifyAnchor(href.slice(1))}`

    const [rawPath, hash] = href.split('#')
    // Normalize ../fquery/Foo.html or fquery/Foo.html -> fquery/Foo.html
    const cleaned = rawPath.replace(/^(\.\.\/)+/, '').replace(/^\.\//, '')

    // Match library root links: fquery/ or fquery/index.html or fquery/fquery-library.html
    for (const p of PACKAGES) {
      if (
        cleaned === `${p.name}/` ||
        cleaned === `${p.name}/index.html` ||
        cleaned === `${p.name}/${p.name}-library.html` ||
        cleaned === 'index.html'
      ) {
        const targetPkg = cleaned === 'index.html' ? pkgName : p.name
        return `/api/${targetPkg}/${hash ? '#' + slugifyAnchor(hash) : ''}`
      }
    }

    // Exact member page link e.g. fquery_core/QueryCache/build.html
    if (memberHrefToAnchor.has(cleaned)) {
      return memberHrefToAnchor.get(cleaned)
    }

    // Match top-level symbol page e.g. fquery/QueryBuilder-class.html
    const topMatch = cleaned.match(/^([^/]+)\/([^/]+?)(?:-(class|mixin))?\.html$/)
    if (topMatch) {
      const targetPkg = topMatch[1]
      const symName = topMatch[2]
      if (PACKAGES.some((p) => p.name === targetPkg)) {
        return `/api/${targetPkg}/${symName}${hash ? '#' + slugifyAnchor(hash) : ''}`
      }
    }

    // Member page fallback if not emitted (e.g., constructors / omitted overrides) -> link to owning class page
    const memMatch = cleaned.match(/^([^/]+)\/([^/]+)\/([^/]+)\.html$/)
    if (memMatch) {
      const targetPkg = memMatch[1]
      const clsName = memMatch[2]
      if (PACKAGES.some((p) => p.name === targetPkg)) {
        return `/api/${targetPkg}/${clsName}`
      }
    }

    return ''
  }
}

function parseHtml(html) {
  return parse(html, HTML_PARSE_OPTS)
}

function parseSidebarCategories(pkgDir, libraryName) {
  const sidebarPath = path.join(pkgDir, 'doc', 'api', libraryName, `${libraryName}-library-sidebar.html`)
  const html = fs.readFileSync(sidebarPath, 'utf8')
  const dom = parseHtml(html)
  const categories = []
  let current = null

  for (const li of dom.querySelectorAll('ol > li')) {
    const cls = li.getAttribute('class') || ''
    if (cls.includes('section-title')) {
      const title = li.textContent.trim()
      current = { title, items: [] }
      categories.push(current)
    } else if (current) {
      const a = li.querySelector('a')
      if (!a) continue
      const name = a.textContent.trim()
      const href = a.getAttribute('href') || ''
      const file = href.replace(/^[^/]+\//, '')
      current.items.push({ name, file, href })
    }
  }
  return categories
}

function collectPackageModel(pkg) {
  const libDir = path.join(pkg.pkgDir, 'doc', 'api', pkg.libraryName)
  const libIndexHtml = fs.readFileSync(path.join(libDir, 'index.html'), 'utf8')
  const libDom = parseHtml(libIndexHtml)
  const categories = parseSidebarCategories(pkg.pkgDir, pkg.libraryName)

  const symbolMap = new Map()
  const memberHrefToAnchor = new Map()
  const symbols = []

  const sectionKindMap = new Map([
    ['Classes', 'class'],
    ['Enums', 'enum'],
    ['Mixins', 'mixin'],
    ['Functions', 'function'],
    ['Typedefs', 'typedef'],
    ['Exceptions', 'exception'],
    ['Extensions', 'extension'],
    ['Constants', 'constant'],
    ['Properties', 'property'],
  ])

  for (const cat of categories) {
    const categoryKind = sectionKindMap.get(cat.title) || cat.title.toLowerCase()
    for (const item of cat.items) {
      const filePath = path.join(libDir, item.file)
      if (!fs.existsSync(filePath)) continue
      const html = fs.readFileSync(filePath, 'utf8')
      const dom = parseHtml(html)

      // Pre-index only member sections we actually emit (`constructors` and `operators` are omitted)
      const usedAnchors = new Set()
      for (const sec of dom.querySelectorAll('section.summary')) {
        const secId = sec.getAttribute('id') || ''
        if (!['values', 'constants', 'instance-properties', 'instance-methods', 'static-methods'].includes(secId)) {
          continue
        }
        const dts = sec.querySelectorAll(':scope > dl > dt')
        const dds = sec.querySelectorAll(':scope > dl > dd')
        for (let i = 0; i < dts.length && i < dds.length; i++) {
          const dt = dts[i]
          const dd = dds[i]
          const idAttr = dt.getAttribute('id') || ''
          const nameEl = dt.querySelector('.name a')
          if (!nameEl) continue
          const memberName = decodeHtml(dt.querySelector('.name')?.textContent || '').replace(/\s+/g, ' ').trim()
          const rawHref = nameEl.getAttribute('href') || ''
          const cleanedHref = rawHref.replace(/^(\.\.\/)+/, '').replace(/^\.\//, '')
          const isExternalSdk = /^https?:\/\//i.test(rawHref)
          const isInherited =
            (dt.getAttribute('class') || '').includes('inherited') ||
            dd.querySelector('.feature')?.textContent?.includes('inherited')
          const hasExt = categoryKind !== 'extension' && dd.querySelector('p.from-extension') !== null

          if (isExternalSdk || hasExt) continue
          if (secId === 'instance-properties' && SKIP_PROPERTY_NAMES.has(memberName)) continue
          if ((secId === 'instance-methods' || secId === 'static-methods') && (isInherited || SKIP_METHOD_NAMES.has(memberName))) {
            continue
          }

          const baseAnchor = slugifyAnchor(idAttr || nameEl.textContent)
          let anchor = baseAnchor
          let suffix = 2
          while (usedAnchors.has(anchor)) {
            anchor = `${baseAnchor}-${suffix++}`
          }
          usedAnchors.add(anchor)
          if (cleanedHref.startsWith(`${pkg.libraryName}/`)) {
            memberHrefToAnchor.set(cleanedHref, `/api/${pkg.name}/${item.name}#${anchor}`)
          }
        }
      }

      const sym = {
        name: item.name,
        file: item.file,
        categoryTitle: cat.title,
        kind: categoryKind,
        dom,
      }
      symbolMap.set(item.name, sym)
      symbols.push(sym)
    }
  }

  return { pkg, libDom, categories, symbols, symbolMap, memberHrefToAnchor }
}

function toPlainDescription(markdown, fallback) {
  if (!markdown) return fallback
  const firstPara = markdown.split(/\r?\n\r?\n/)[0] || ''
  const plain = firstPara
    .replace(/```[\s\S]*?```/g, '')
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
    .replace(/[`*_>#]/g, '')
    .replace(/\s+/g, ' ')
    .trim()
  if (!plain) return fallback
  return plain.length > 160 ? `${plain.slice(0, 157).trimEnd()}...` : plain
}

function generateSymbolPage(model, sym, resolveHref) {
  const { pkg, memberHrefToAnchor } = model
  const dom = sym.dom
  const main = dom.querySelector('#dartdoc-main-content')
  if (!main) return ''

  const h1 = main.querySelector('h1')
  const titleText = h1 ? decodeHtml(h1.textContent).replace(/\s+/g, ' ').trim() : sym.name
  const modifiers = [...(h1?.querySelectorAll('.feature') || [])].map((f) => f.textContent.trim())

  const kindBadgeLabel = sym.kind
  const badgeHtml = [
    `<Badge type="info" text="${kindBadgeLabel}" />`,
    ...modifiers.map((m) => `<Badge type="warning" text="${m}" />`),
  ].join(' ')

  const descSec = main.querySelector(':scope > section.desc.markdown')
  const descMd = htmlToMarkdown(descSec, resolveHref)
  const fallbackDesc = `${sym.name} ${sym.kind} in the ${pkg.name} Dart & Flutter async state management package.`
  const metaDescription = toPlainDescription(descMd, fallbackDesc)

  const lines = []
  lines.push('---')
  lines.push(`title: ${JSON.stringify(sym.name)}`)
  lines.push(`titleTemplate: ${JSON.stringify(`:title — ${pkg.name} API`)}`)
  lines.push(`description: ${JSON.stringify(metaDescription)}`)
  lines.push('outline: [2, 3]')
  lines.push('---')
  lines.push('')
  lines.push(`# ${sym.name} ${badgeHtml}`)
  lines.push('')

  // Standalone function / typedef multi-line signature right under title
  const topSignature = main.querySelector(':scope > section.multi-line-signature')

  // Show generic declaration header only for classes/mixins/extensions (functions & typedefs already include full signature below)
  if (!topSignature && titleText.includes('<')) {
    const cleanTitle = titleText.replace(/\s+(class|enum|mixin|typedef|extension|function)\b.*$/i, '').trim()
    lines.push('```dart')
    lines.push(`${cleanTitle}`)
    lines.push('```')
    lines.push('')
  }

  if (topSignature) {
    const sig = formatSignatureFromMultiLine(topSignature)
    if (sig) {
      lines.push('```dart')
      lines.push(sig)
      lines.push('```')
      lines.push('')
    }
  }

  // Main description
  if (descMd) {
    lines.push(descMd)
    lines.push('')
  }

  // Member sections (only authored object members: enum values, properties, methods, static methods)
  const sectionTitles = new Map([
    ['values', 'Enum Values'],
    ['instance-properties', 'Properties'],
    ['instance-methods', 'Methods'],
    ['static-methods', 'Static Methods'],
  ])

  const libDir = path.join(pkg.pkgDir, 'doc', 'api', pkg.libraryName)

  for (const sec of main.querySelectorAll(':scope > section.summary')) {
    const secId = sec.getAttribute('id') || ''
    if (!sectionTitles.has(secId)) continue
    const heading = sectionTitles.get(secId)

    const dts = sec.querySelectorAll(':scope > dl > dt')
    const dds = sec.querySelectorAll(':scope > dl > dd')
    if (dts.length === 0) continue

    const primaryMembers = []

    for (let i = 0; i < dts.length && i < dds.length; i++) {
      const dt = dts[i]
      const dd = dds[i]
      const dtCls = dt.getAttribute('class') || ''
      const idAttr = dt.getAttribute('id') || ''
      const nameLink = dt.querySelector('.name a')
      const memberName = decodeHtml(dt.querySelector('.name')?.textContent || '').replace(/\s+/g, ' ').trim()
      const rawHref = nameLink?.getAttribute('href') || ''
      const isExternalSdk = /^https?:\/\//i.test(rawHref)
      const isInherited = dtCls.includes('inherited') || dd.querySelector('.feature')?.textContent?.includes('inherited')
      const hasExt = sym.kind !== 'extension' && dd.querySelector('p.from-extension') !== null

      // Exclude external SDK members, extension-injected members on classes/enums, and inherited/framework boilerplate methods
      if (isExternalSdk || hasExt) continue
      if (secId === 'instance-properties' && SKIP_PROPERTY_NAMES.has(memberName)) continue
      if (
        (secId === 'instance-methods' || secId === 'static-methods') &&
        (isInherited || SKIP_METHOD_NAMES.has(memberName))
      ) {
        continue
      }

      // Compute stable anchor matching memberHrefToAnchor
      const cleanedHref = rawHref.replace(/^(\.\.\/)+/, '').replace(/^\.\//, '')
      let anchor = slugifyAnchor(idAttr || memberName)
      const mappedUrl = memberHrefToAnchor.get(cleanedHref)
      if (mappedUrl && mappedUrl.includes('#')) {
        anchor = mappedUrl.split('#')[1]
      }

      // Keep meaningful modifiers (e.g. final, late, const); hide noisy inherited/override/no-setter tags
      const featureBadges = [
        ...dd.querySelectorAll('.features .feature'),
      ]
        .map((el) => el.textContent.trim())
        .filter((f) => f && !['getter/setter pair', 'inherited', 'no setter', 'override'].includes(f))

      // Read full detail page if available inside this package
      let signatureBlock = ''
      let memberDescMd = ''
      const localRelFromLib = cleanedHref.startsWith(`${pkg.libraryName}/`)
        ? cleanedHref.slice(pkg.libraryName.length + 1)
        : ''
      const detailPath = localRelFromLib ? path.join(libDir, localRelFromLib) : ''

      if (detailPath && fs.existsSync(detailPath)) {
        const detailHtml = fs.readFileSync(detailPath, 'utf8')
        const detailDom = parseHtml(detailHtml)
        const detailMain = detailDom.querySelector('#dartdoc-main-content')
        if (detailMain) {
          const sigEl =
            detailMain.querySelector(':scope > section.multi-line-signature') ||
            detailMain.querySelector('#getter > section.multi-line-signature') ||
            detailMain.querySelector('section.multi-line-signature')
          if (sigEl) {
            signatureBlock = formatSignatureFromMultiLine(sigEl)
          }
          const detailDescEl =
            detailMain.querySelector(':scope > section.desc.markdown') ||
            detailMain.querySelector('#getter > section.desc.markdown') ||
            detailMain.querySelector('section.desc.markdown')
          memberDescMd = htmlToMarkdown(detailDescEl, resolveHref)
        }
      }

      if (!signatureBlock) {
        signatureBlock = formatSummarySignature(dt)
      }
      if (!memberDescMd) {
        memberDescMd = htmlToMarkdown(dd, resolveHref)
      }

      primaryMembers.push({
        name: memberName,
        anchor,
        signature: signatureBlock,
        badges: featureBadges,
        desc: memberDescMd,
      })
    }

    if (primaryMembers.length === 0) continue

    lines.push(`## ${heading}`)
    lines.push('')

    for (const m of primaryMembers) {
      const badgeStr = m.badges
        .map((b) => `<Badge type="info" text="${b}" />`)
        .join(' ')

      const headingTitle = escapeVueInText(m.name)
      lines.push(`### ${headingTitle}${badgeStr ? ' ' + badgeStr : ''} {#${m.anchor}}`)
      lines.push('')
      if (m.signature) {
        lines.push('```dart')
        lines.push(m.signature)
        lines.push('```')
        lines.push('')
      }
      if (m.desc) {
        lines.push(m.desc)
        lines.push('')
      }
    }
  }

  return lines.join('\n').replace(/\n{3,}/g, '\n\n').trim() + '\n'
}

function generateLibraryOverviewPage(model, resolveHref, coreSymbolNames) {
  const { pkg, libDom, categories, symbolMap } = model
  const main = libDom.querySelector('#dartdoc-main-content')
  const descSec = main?.querySelector(':scope > section.desc.markdown')
  const descMd = htmlToMarkdown(descSec, resolveHref)
  const metaDescription = toPlainDescription(descMd, pkg.tagline)

  const lines = []
  lines.push('---')
  lines.push(`title: ${JSON.stringify(`${pkg.name} API Reference`)}`)
  lines.push('titleTemplate: ":title — fquery"')
  lines.push(`description: ${JSON.stringify(metaDescription)}`)
  lines.push('outline: [2, 3]')
  lines.push('---')
  lines.push('')
  lines.push(`# \`${pkg.name}\` API Reference`)
  lines.push('')
  if (descMd) {
    lines.push(descMd)
  } else {
    lines.push(pkg.tagline)
  }
  lines.push('')

  for (const cat of categories) {
    if (cat.items.length === 0) continue

    // On `fquery`, separate Flutter-specific classes from re-exported `fquery_core` classes in the table for readability
    if (pkg.name === 'fquery' && cat.title === 'Classes' && coreSymbolNames.size > 0) {
      const flutterItems = cat.items.filter((i) => !coreSymbolNames.has(i.name))
      const reexportedItems = cat.items.filter((i) => coreSymbolNames.has(i.name))

      if (flutterItems.length > 0) {
        lines.push('## Flutter Classes & Widgets')
        lines.push('')
        renderSummaryTable(lines, pkg, flutterItems, symbolMap, resolveHref)
      }
      if (reexportedItems.length > 0) {
        lines.push('## Re-exported Core Classes (`fquery_core`)')
        lines.push('')
        renderSummaryTable(lines, pkg, reexportedItems, symbolMap, resolveHref)
      }
      continue
    }

    lines.push(`## ${cat.title}`)
    lines.push('')
    renderSummaryTable(lines, pkg, cat.items, symbolMap, resolveHref)
  }

  return lines.join('\n').replace(/\n{3,}/g, '\n\n').trim() + '\n'
}

function renderSummaryTable(lines, pkg, items, symbolMap, resolveHref) {
  lines.push('| Symbol | Description |')
  lines.push('| --- | --- |')
  for (const item of items) {
    const sym = symbolMap.get(item.name)
    const descSec = sym?.dom.querySelector('#dartdoc-main-content > section.desc.markdown')
    const firstPara = descSec?.querySelector('p') || descSec
    let desc = htmlToMarkdown(firstPara, resolveHref).replace(/\r?\n/g, ' ').replace(/\|/g, '\\|').trim()
    if (!desc) desc = '—'
    lines.push(`| [\`${item.name}\`](/api/${pkg.name}/${item.name}) | ${desc} |`)
  }
  lines.push('')
}

function buildPackageSidebar(pkg, categories, coreSymbolNames) {
  const otherPkg = PACKAGES.find((p) => p.name !== pkg.name)
  const groups = [
    {
      text: 'API Reference',
      items: [
        { text: '← Back to Guide', link: '/getting-started' },
        { text: 'All API Packages', link: '/api/' },
        { text: `${pkg.title} Overview`, link: `/api/${pkg.name}/` },
        ...(otherPkg ? [{ text: `Switch to ${otherPkg.title}`, link: `/api/${otherPkg.name}/` }] : []),
      ],
    },
  ]

  for (const cat of categories) {
    if (cat.items.length === 0) continue

    if (pkg.name === 'fquery' && cat.title === 'Classes' && coreSymbolNames.size > 0) {
      const flutterItems = cat.items.filter((i) => !coreSymbolNames.has(i.name))
      const coreItems = cat.items.filter((i) => coreSymbolNames.has(i.name))
      if (flutterItems.length > 0) {
        groups.push({
          text: 'Widgets & Instances',
          collapsed: false,
          items: flutterItems.map((i) => ({ text: i.name, link: `/api/${pkg.name}/${i.name}` })),
        })
      }
      if (coreItems.length > 0) {
        groups.push({
          text: 'Core Classes (Re-exported)',
          collapsed: true,
          items: coreItems.map((i) => ({ text: i.name, link: `/api/${pkg.name}/${i.name}` })),
        })
      }
      continue
    }

    const label = pkg.name === 'fquery' && cat.title === 'Functions' ? 'Hooks (Functions)' : cat.title
    const shouldCollapse =
      pkg.name === 'fquery' && ['Enums', 'Mixins', 'Typedefs', 'Exceptions', 'Extensions'].includes(cat.title)

    groups.push({
      text: label,
      collapsed: shouldCollapse,
      items: cat.items.map((i) => ({ text: i.name, link: `/api/${pkg.name}/${i.name}` })),
    })
  }

  return groups
}

function generateApiLandingPage(models) {
  const fqueryModel = models.find((m) => m.pkg.name === 'fquery')
  const coreModel = models.find((m) => m.pkg.name === 'fquery_core')

  return `---
title: "API Reference"
description: "Complete Dart & Flutter API reference for fquery and fquery_core, generated directly from package doc comments."
outline: [2, 3]
---

# API Reference

Complete API documentation generated directly from the Dart doc comments (\`dart doc\`) of both monorepo packages.

## Packages

| Package | Purpose | Documented Symbols | Entry Point |
| --- | --- | --- | --- |
| [\`fquery\`](/api/fquery/) | Flutter widgets (\`QueryBuilder\`, \`MutationBuilder\`, \`InfiniteQueryBuilder\`), Flutter Hooks (\`useQuery\`, \`useMutation\`), and re-exported core primitives | ${fqueryModel.symbols.length} | [Browse \`fquery\` API →](/api/fquery/) |
| [\`fquery_core\`](/api/fquery_core/) | Pure Dart caching engine, \`QueryCache\`, observers, infinite pagination, and mutations | ${coreModel.symbols.length} | [Browse \`fquery_core\` API →](/api/fquery_core/) |

## Quick Links

### Flutter (\`fquery\`)
- **Providers & Widgets**: [\`CacheProvider\`](/api/fquery/CacheProvider) · [\`QueryBuilder\`](/api/fquery/QueryBuilder) · [\`InfiniteQueryBuilder\`](/api/fquery/InfiniteQueryBuilder) · [\`MutationBuilder\`](/api/fquery/MutationBuilder) · [\`QueriesBuilder\`](/api/fquery/QueriesBuilder) · [\`IsFetchingBuilder\`](/api/fquery/IsFetchingBuilder)
- **Hooks**: [\`useQuery\`](/api/fquery/useQuery) · [\`useInfiniteQuery\`](/api/fquery/useInfiniteQuery) · [\`useMutation\`](/api/fquery/useMutation) · [\`useQueries\`](/api/fquery/useQueries) · [\`useIsFetching\`](/api/fquery/useIsFetching)
- **Imperative Instances**: [\`QueryInstance\`](/api/fquery/QueryInstance) · [\`InfiniteQueryInstance\`](/api/fquery/InfiniteQueryInstance) · [\`QueriesInstance\`](/api/fquery/QueriesInstance)

### Core (\`fquery_core\`)
- **Cache & Keys**: [\`QueryCache\`](/api/fquery_core/QueryCache) · [\`QueryKey\`](/api/fquery_core/QueryKey) · [\`DefaultQueryOptions\`](/api/fquery_core/DefaultQueryOptions)
- **Observers**: [\`QueryObserver\`](/api/fquery_core/QueryObserver) · [\`InfiniteQueryObserver\`](/api/fquery_core/InfiniteQueryObserver) · [\`MutationObserver\`](/api/fquery_core/MutationObserver) · [\`QueriesObserver\`](/api/fquery_core/QueriesObserver)
- **Models & Options**: [\`QueryOptions\`](/api/fquery_core/QueryOptions) · [\`QueryResult\`](/api/fquery_core/QueryResult) · [\`InfiniteQueryOptions\`](/api/fquery_core/InfiniteQueryOptions) · [\`InfiniteQueryResult\`](/api/fquery_core/InfiniteQueryResult) · [\`MutationOptions\`](/api/fquery_core/MutationOptions) · [\`MutationResult\`](/api/fquery_core/MutationResult)
`
}

async function main() {
  if (!fromExisting) {
    for (const pkg of PACKAGES) {
      runDartdoc(pkg)
    }
  } else {
    console.log('[docs:api] Skipping dart doc generation (--from-existing); reading packages/*/doc/api...')
  }

  fs.rmSync(API_OUT_DIR, { recursive: true, force: true })
  fs.mkdirSync(API_OUT_DIR, { recursive: true })

  const models = PACKAGES.map(collectPackageModel)
  const coreModel = models.find((m) => m.pkg.name === 'fquery_core')
  const coreSymbolNames = new Set(coreModel.symbols.map((s) => s.name))

  const sidebarConfig = {
    '/api/': [
      {
        text: 'API Reference',
        items: [
          { text: 'Overview', link: '/api/' },
          { text: 'fquery (Flutter)', link: '/api/fquery/' },
          { text: 'fquery_core (Dart)', link: '/api/fquery_core/' },
        ],
      },
      {
        text: 'Documentation',
        items: [
          { text: '← Back to Guide', link: '/getting-started' },
        ],
      },
    ],
  }

  for (const model of models) {
    const { pkg, symbols, symbolMap, memberHrefToAnchor, categories } = model
    const pkgOutDir = path.join(API_OUT_DIR, pkg.name)
    fs.mkdirSync(pkgOutDir, { recursive: true })

    const resolveHref = buildLinkResolver(pkg.name, symbolMap, memberHrefToAnchor)

    // Library index page
    const indexMd = generateLibraryOverviewPage(model, resolveHref, coreSymbolNames)
    fs.writeFileSync(path.join(pkgOutDir, 'index.md'), indexMd, 'utf8')

    // Individual symbol pages
    for (const sym of symbols) {
      const symMd = generateSymbolPage(model, sym, resolveHref)
      fs.writeFileSync(path.join(pkgOutDir, `${sym.name}.md`), symMd, 'utf8')
    }

    sidebarConfig[`/api/${pkg.name}/`] = buildPackageSidebar(pkg, categories, coreSymbolNames)
    console.log(`[docs:api] Generated ${symbols.length + 1} VitePress pages for ${pkg.name}.`)
  }

  fs.writeFileSync(path.join(API_OUT_DIR, 'index.md'), generateApiLandingPage(models), 'utf8')
  fs.writeFileSync(SIDEBAR_OUT_PATH, JSON.stringify(sidebarConfig, null, 2) + '\n', 'utf8')
  console.log(`[docs:api] Wrote sidebar manifest to ${path.relative(ROOT_DIR, SIDEBAR_OUT_PATH)}`)
}

main().catch((err) => {
  console.error(err)
  process.exit(1)
})
