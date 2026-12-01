#!/usr/bin/env bash
# Install Capacitor into an existing web project and add the Android platform.
# Usage: init-capacitor.sh [options] <project-dir> <appId> <appName> [webDir]
#
# Options:
#   --no-install   skip the npm/pnpm/yarn/bun install step
#   --dry-run      print what would happen, change nothing
#   -h, --help     this text
#
# Env overrides: PM=npm|pnpm|yarn|bun  CAP_BIN=cap  NO_INSTALL=1  DRY_RUN=1
set -euo pipefail

usage() {
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
}

no_install="${NO_INSTALL:-0}"
dry_run="${DRY_RUN:-0}"
positional=()

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --no-install) no_install=1 ;;
    --dry-run) dry_run=1 ;;
    -*) echo "error: unknown option $1" >&2; usage >&2; exit 2 ;;
    *) positional+=("$1") ;;
  esac
  shift
done

dir="${positional[0]:-}"
app_id="${positional[1]:-}"
app_name="${positional[2]:-}"
web_dir="${positional[3]:-}"

if [ -z "$dir" ] || [ -z "$app_id" ] || [ -z "$app_name" ]; then
  usage >&2
  exit 2
fi

[ -d "$dir" ] || { echo "error: $dir is not a directory" >&2; exit 1; }
[ -f "$dir/package.json" ] || { echo "error: no package.json in $dir" >&2; exit 1; }
cd "$dir"

# --- validation -------------------------------------------------------------

# Android application IDs are Java packages: lowercase, at least two segments.
if ! printf '%s' "$app_id" | grep -Eq '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'; then
  echo "error: appId '$app_id' must look like com.example.app (lowercase, at least two segments)" >&2
  exit 1
fi

reserved='abstract|assert|boolean|break|byte|case|catch|char|class|const|continue|default|do|double|else|enum|extends|final|finally|float|for|goto|if|implements|import|instanceof|int|interface|long|native|new|package|private|protected|public|return|short|static|strictfp|super|switch|synchronized|this|throw|throws|transient|try|void|volatile|while|true|false|null'
last_segment="${app_id##*.}"
if printf '%s' "$last_segment" | grep -Eqx "$reserved"; then
  echo "error: appId segment '$last_segment' is a reserved Java word" >&2
  exit 1
fi

if printf '%s' "$app_name" | grep -Eq '[<>&"]'; then
  echo "error: appName cannot contain < > & or \" (it is written into Android resources)" >&2
  exit 1
fi

if [ -z "$web_dir" ]; then
  for candidate in dist build out www public; do
    if [ -d "$candidate" ]; then web_dir="$candidate"; break; fi
  done
fi
[ -n "$web_dir" ] || { echo "error: pass webDir explicitly (dist/build/out/www)" >&2; exit 1; }
case "$web_dir" in
  /*|..* ) echo "error: webDir must be relative to the project" >&2; exit 1 ;;
esac

# --- package manager --------------------------------------------------------

pm="${PM:-npm}"
if [ -z "${PM:-}" ]; then
  if [ -f bun.lock ] || [ -f bun.lockb ]; then pm="bun"
  elif [ -f pnpm-lock.yaml ]; then pm="pnpm"
  elif [ -f yarn.lock ]; then pm="yarn"
  fi
fi

case "$pm" in
  npm|pnpm|yarn|bun) ;;
  *) echo "error: unsupported package manager '$pm'" >&2; exit 1 ;;
esac

# Capacitor 9 needs Node 24; Capacitor 8 needs Node 20.
node_major=$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)
if [ "$node_major" -lt 20 ]; then
  echo "!!  Node $node_major is too old for current Capacitor (need 20+, ideally 24)." >&2
fi

cap() {
  if [ -n "${CAP_BIN:-}" ]; then "$CAP_BIN" "$@"; return; fi
  case "$pm" in
    bun) bunx cap "$@" ;;
    pnpm) pnpm exec cap "$@" ;;
    yarn) yarn cap "$@" ;;
    *) npx cap "$@" ;;
  esac
}

install_deps() {
  case "$pm" in
    bun) bun add @capacitor/core @capacitor/android && bun add -d @capacitor/cli ;;
    pnpm) pnpm add @capacitor/core @capacitor/android && pnpm add -D @capacitor/cli ;;
    yarn) yarn add @capacitor/core @capacitor/android && yarn add -D @capacitor/cli ;;
    *) npm install @capacitor/core @capacitor/android && npm install -D @capacitor/cli ;;
  esac
}

plan() {
  # eval is deliberate: the caller passes a full command line to log verbatim.
  # shellcheck disable=SC2294
  if [ "$dry_run" = "1" ]; then echo "DRY: $*"; else eval "$@"; fi
}

echo "==> Project $dir ($pm), appId $app_id, webDir $web_dir"

# --- dependencies -----------------------------------------------------------

if [ "$no_install" = "1" ]; then
  echo "==> Skipping dependency install (--no-install)"
elif [ "$dry_run" = "1" ]; then
  echo "DRY: install @capacitor/core @capacitor/android @capacitor/cli with $pm"
else
  echo "==> Installing Capacitor"
  install_deps
fi

# --- config -----------------------------------------------------------------

if [ -f capacitor.config.ts ] || [ -f capacitor.config.js ] ||
   [ -f capacitor.config.json ] || [ -f capacitor.config.jsonc ]; then
  echo "==> Keeping existing Capacitor config (verify appId and webDir)"
elif node -e 'const p=require("./package.json");process.exit((p.dependencies?.typescript||p.devDependencies?.typescript)?0:1)' 2>/dev/null; then
  echo "==> Writing capacitor.config.ts"
  if [ "$dry_run" = "1" ]; then
    echo "DRY: capacitor.config.ts"
  else
    cat > capacitor.config.ts <<EOF
import type { CapacitorConfig } from '@capacitor/cli'

const config: CapacitorConfig = {
  appId: '$app_id',
  appName: '$app_name',
  webDir: '$web_dir',
}

export default config
EOF
  fi
else
  echo "==> Writing capacitor.config.json"
  if [ "$dry_run" = "1" ]; then
    echo "DRY: capacitor.config.json"
  else
    cat > capacitor.config.json <<EOF
{
  "appId": "$app_id",
  "appName": "$app_name",
  "webDir": "$web_dir"
}
EOF
  fi
fi

# --- android platform -------------------------------------------------------

if [ -d android ]; then
  echo "==> Android platform already present"
else
  echo "==> Adding Android platform"
  plan cap add android
fi

if [ -d "$web_dir" ]; then
  echo "==> Syncing web assets"
  plan cap sync android
else
  echo "!!  $web_dir does not exist yet; build the web app, then run: npx cap sync android"
fi

if [ "$dry_run" = "1" ]; then
  echo "==> Dry run finished, nothing changed"
  exit 0
fi

cat <<EOF

Next:
  1. Build web assets:      $pm run build
  2. Sync into the APK:     npx cap sync android
  3. Icons and splash:      npx @capacitor/assets generate --android
  4. Build an APK locally:  $(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/build-local.sh "$(pwd)"
     or in CI:              $(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ci-build.sh "$(pwd)"
EOF
