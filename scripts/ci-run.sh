#!/usr/bin/env bash
# Run the app in GitHub Actions: build it, serve the web build, drive it in a headless
# browser, and optionally boot an Android emulator, install the APK and launch it.
# Downloads the screenshots and the APK here.
#
# Usage: ci-run.sh [project-dir] [options]
#
# Options:
#   --emulator           also run the APK on an Android emulator (slower, ~10 min)
#   --workflow NAME      workflow file (default app-ci.yml)
#   --output DIR         where screenshots and the APK land
#   --no-wait            trigger and print the run URL
#   --update-workflow    overwrite an existing workflow file
#   -h, --help           this text
set -euo pipefail

usage() { sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; }

dir="."
emulator="false"
workflow="app-ci.yml"
output=""
wait_for=1
update_workflow=0

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --emulator) emulator="true" ;;
    --workflow) workflow="${2:?missing value}"; shift ;;
    --output) output="${2:?missing value}"; shift ;;
    --no-wait) wait_for=0 ;;
    --update-workflow) update_workflow=1 ;;
    -*) echo "error: unknown option $1" >&2; exit 2 ;;
    *) dir="$1" ;;
  esac
  shift
done

cd "$dir"
git rev-parse --show-toplevel >/dev/null 2>&1 || {
  echo "error: $(pwd) is not inside a git repo; git init and add a GitHub remote first" >&2
  exit 1
}
cd "$(git rev-parse --show-toplevel)"

command -v gh >/dev/null || { echo "error: gh is not installed" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "error: run 'gh auth login' first" >&2; exit 1; }
git remote get-url origin >/dev/null 2>&1 || { echo "error: no git remote named origin" >&2; exit 1; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p .github/workflows
if [ ! -f ".github/workflows/$workflow" ] || [ "$update_workflow" = "1" ]; then
  cp "$here/../templates/$workflow" ".github/workflows/$workflow"
  echo "==> Added .github/workflows/$workflow"
fi

# The smoke runner is generated next to the workflow so the project does not need
# Playwright as a dependency.
if [ ! -f tests/ci-smoke.mjs ] && [ -f "$here/../templates/ci-smoke.mjs" ]; then
  mkdir -p tests
  cp "$here/../templates/ci-smoke.mjs" tests/ci-smoke.mjs
  echo "==> Added tests/ci-smoke.mjs (generic smoke checks; edit it to drive your app)"
fi

git add -A
if git diff --cached --quiet; then
  echo "==> Nothing to commit"
else
  git commit -m "ci: run the app in actions" >/dev/null
fi

branch=$(git rev-parse --abbrev-ref HEAD)
echo "==> Pushing $branch"
git push -u origin "$branch" >/dev/null

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "==> Triggering $workflow (emulator=$emulator)"
for _ in $(seq 1 10); do
  gh workflow run "$workflow" --ref "$branch" -f "emulator=$emulator" 2>/dev/null && break
  sleep 3
done

run_id=""
for _ in $(seq 1 20); do
  run_id=$(gh run list --workflow "$workflow" --branch "$branch" --limit 10 \
    --json databaseId,createdAt \
    -q "[.[] | select(.createdAt >= \"$since\")][0].databaseId" 2>/dev/null || true)
  [ -n "$run_id" ] && [ "$run_id" != "null" ] && break
  sleep 3
done

if [ -z "$run_id" ] || [ "$run_id" = "null" ]; then
  echo "error: could not find the triggered run; check 'gh run list'" >&2
  exit 1
fi

if [ "$wait_for" = "0" ]; then
  echo "==> Run $run_id triggered (not waiting)"
  exit 0
fi

echo "==> Watching run $run_id"
if ! gh run watch "$run_id" --exit-status --interval 20; then
  gh run view "$run_id" --log-failed || true
  echo "error: CI run failed" >&2
  exit 1
fi

if [ -z "$output" ]; then
  if [ -d /sdcard/Pictures ] && [ -w /sdcard/Pictures ]; then
    output="/sdcard/Pictures"
  else
    output="./ci-artifacts"
  fi
fi
mkdir -p "$output"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for name in web-smoke app-debug-apk emulator-screenshot; do
  gh run download "$run_id" --name "$name" --dir "$tmp/$name" >/dev/null 2>&1 || true
done

found=0
while IFS= read -r file; do
  cp "$file" "$output/"
  echo "==> $(basename "$file") -> $output/"
  found=1
done < <(find "$tmp" -type f \( -name '*.png' -o -name '*.apk' -o -name '*.json' \))

if [ "$found" = "0" ]; then
  echo "!!  No screenshots or APK in the artifacts. Inspect the run: gh run view $run_id"
fi
