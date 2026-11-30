import { execSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const __filename = fileURLToPath(import.meta.url)
const __dirname = path.dirname(__filename)
const DOCS_DIR = path.resolve(__dirname, '..')
const ROOT_DIR = path.resolve(DOCS_DIR, '..')
const LIVE_APP_DIR = path.join(DOCS_DIR, 'live_app')
const OUT_DIR = path.join(DOCS_DIR, 'public', 'live-app')
const BASE_HREF_MARKER = path.join(OUT_DIR, '.base-href')

const isGhPages = Boolean(process.env.GITHUB_PAGES || process.env.GITHUB_ACTIONS)
const baseHref = isGhPages ? '/fquery/live-app/' : '/live-app/'
const force = process.argv.includes('--force')

function getNewestMtimeMs(dirOrFile) {
  if (!fs.existsSync(dirOrFile)) return 0
  const stat = fs.statSync(dirOrFile)
  if (!stat.isDirectory()) return stat.mtimeMs

  let newest = stat.mtimeMs
  for (const entry of fs.readdirSync(dirOrFile, { withFileTypes: true })) {
    if (entry.name.startsWith('.') || entry.name === 'build') continue
    const mtime = getNewestMtimeMs(path.join(dirOrFile, entry.name))
    if (mtime > newest) newest = mtime
  }
  return newest
}

function isUpToDate() {
  if (force || process.env.CI) return false
  const outEntry = path.join(OUT_DIR, 'main.dart.js')
  if (!fs.existsSync(outEntry) || !fs.existsSync(BASE_HREF_MARKER)) {
    return false
  }
  const previousBase = fs.readFileSync(BASE_HREF_MARKER, 'utf8').trim()
  if (previousBase !== baseHref) return false

  const builtTime = fs.statSync(outEntry).mtimeMs
  const watchPaths = [
    path.join(LIVE_APP_DIR, 'lib'),
    path.join(LIVE_APP_DIR, 'web'),
    path.join(LIVE_APP_DIR, 'pubspec.yaml'),
    path.join(ROOT_DIR, 'packages', 'fquery', 'lib'),
    path.join(ROOT_DIR, 'packages', 'fquery_core', 'lib'),
    path.join(ROOT_DIR, 'packages', 'fquery_devtools', 'lib'),
  ]
  const newestSource = Math.max(...watchPaths.map(getNewestMtimeMs))
  return builtTime > newestSource
}

if (isUpToDate()) {
  console.log(`[docs:live-app] Up to date for base-href "${baseHref}" — skipping rebuild.`)
  process.exit(0)
}

console.log(`[docs:live-app] Building Flutter Web demo app (base-href: ${baseHref})...`)
execSync('flutter pub get', { cwd: LIVE_APP_DIR, stdio: 'inherit' })
execSync(
  `flutter build web --release --no-web-resources-cdn --base-href ${baseHref}`,
  { cwd: LIVE_APP_DIR, stdio: 'inherit' }
)

const webBuildDir = path.join(LIVE_APP_DIR, 'build', 'web')
fs.rmSync(OUT_DIR, { recursive: true, force: true })
fs.cpSync(webBuildDir, OUT_DIR, { recursive: true })
fs.writeFileSync(BASE_HREF_MARKER, `${baseHref}\n`, 'utf8')
console.log(`[docs:live-app] Copied bundle to ${path.relative(ROOT_DIR, OUT_DIR)}`)
