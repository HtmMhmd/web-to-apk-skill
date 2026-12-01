#!/usr/bin/env bash
# Detect how a web project can be packaged as an Android APK.
# Usage: detect.sh [--json] [project-dir]
set -euo pipefail

usage() {
  sed -n '2,3p' "$0" | sed 's/^# \{0,1\}//'
}

json=0
dir=""
for arg in "$@"; do
  case "$arg" in
    --json) json=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "error: unknown option $arg" >&2; exit 2 ;;
    *) dir="$arg" ;;
  esac
done
dir="${dir:-.}"

if [ ! -f "$dir/package.json" ]; then
  echo "error: $dir/package.json not found" >&2
  exit 1
fi

node - "$dir" "$json" <<'NODE'
const fs = require('fs')
const path = require('path')

const dir = process.argv[2]
const asJson = process.argv[3] === '1'
const pkg = JSON.parse(fs.readFileSync(path.join(dir, 'package.json'), 'utf8'))
const deps = { ...pkg.dependencies, ...pkg.devDependencies }
const has = (...names) => names.some((n) => deps[n])

const frameworks = []
if (has('next')) frameworks.push('next')
if (has('nuxt')) frameworks.push('nuxt')
if (has('@sveltejs/kit')) frameworks.push('sveltekit')
if (has('astro')) frameworks.push('astro')
if (has('@angular/core')) frameworks.push('angular')
if (has('@ionic/react', '@ionic/angular', '@ionic/vue')) frameworks.push('ionic')
if (has('react-scripts')) frameworks.push('create-react-app')
if (has('vite')) frameworks.push('vite')
if (has('parcel')) frameworks.push('parcel')
if (has('expo')) frameworks.push('expo')

const serverPackages = ['express', 'fastify', 'koa', '@hapi/hapi', '@nestjs/core', 'hono',
  'socket.io', 'apollo-server', 'graphql-yoga', 'restify', 'polka']
const serverDeps = serverPackages.filter((name) => deps[name])
const startCommand = pkg.scripts?.start ? String(pkg.scripts.start) : ''
const buildCommand = pkg.scripts?.build ? String(pkg.scripts.build) : ''
const startEntry = ['server.js', 'server.ts', 'index.js', 'app.js', 'src/server.js', 'src/server.ts']
  .some((file) => fs.existsSync(path.join(dir, file)))
const serverish = serverDeps.length > 0 || /nodemon|tsx|ts-node/.test(startCommand) || startEntry

const candidates = ['dist', 'build', 'out', 'public', 'www', '.output/public', 'build/web']
const present = candidates.filter((candidate) => {
  const full = path.join(dir, candidate)
  return fs.existsSync(full) && fs.statSync(full).isDirectory()
})

let webDir = present[0] || 'dist'
if (!present.length && frameworks.includes('next')) webDir = 'out'
if (!present.length && frameworks.includes('sveltekit')) webDir = 'build'

const serverRendered = frameworks.some((f) => ['next', 'nuxt', 'sveltekit', 'astro'].includes(f))
const notes = []
let strategy = 'capacitor-static'

if (serverish && serverRendered) {
  strategy = 'static-export-or-remote-shell'
  notes.push('The framework renders on the server: use a static export, or point the app at the hosted site with server.url.')
} else if (serverish) {
  strategy = 'split-or-remote-shell'
  notes.push('The project runs its own Node server. An APK cannot run it: host the server and use server.url, or split the UI from the API.')
} else if (serverRendered) {
  strategy = 'static-export-or-remote-shell'
  notes.push('SSR framework detected: export statically or use server.url.')
}

if (!present.length) notes.push(`No build output yet; "${webDir}" is the expected webDir. Build before cap sync.`)
if (has('electron')) notes.push('Electron: only the renderer can be packaged; the main process cannot.')
if (has('expo')) notes.push('React Native project: use Expo/EAS instead of Capacitor.')

const report = {
  project: pkg.name || path.basename(path.resolve(dir)),
  framework: frameworks,
  serverDeps,
  startCommand,
  buildCommand,
  webDir,
  webDirExists: present.length > 0,
  serverish,
  strategy,
  notes,
}

if (asJson) {
  console.log(JSON.stringify(report, null, 2))
  process.exit(0)
}

const pad = (value, n) => String(value).padEnd(n)
console.log(pad('project', 12) + report.project)
console.log(pad('framework', 12) + (frameworks.join(', ') || 'plain html/unknown'))
console.log(pad('server deps', 12) + (serverDeps.join(', ') || 'none'))
console.log(pad('start cmd', 12) + (startCommand || '-'))
console.log(pad('build cmd', 12) + (buildCommand || 'none'))
console.log(pad('webDir', 12) + webDir + (report.webDirExists ? '  (exists)' : '  (missing)'))
console.log(pad('strategy', 12) + strategy)
if (notes.length) {
  console.log('notes')
  for (const note of notes) console.log('  - ' + note)
}
NODE
