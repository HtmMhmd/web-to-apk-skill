#!/usr/bin/env bash
# Build the APK on GitHub Actions and bring it back to this machine.
# Usage: ci-build.sh [project-dir] [options]
#
# Options:
#   --workflow NAME     workflow file name (default android-build.yml)
#   --artifact NAME     artifact name (default app-debug-apk)
#   --output DIR        where to put the APK (default $OUTPUT_DIR, /sdcard/Download, ./apk-output)
#   --update-workflow   overwrite an existing workflow file with the template
#   --no-wait           trigger the run and print its URL without waiting
#   -h, --help          this text
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; }

dir="."
workflow="android-build.yml"
artifact="app-debug-apk"
output=""
update_workflow=0
wait_for=1

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --workflow) workflow="${2:?missing value}"; shift ;;
    --artifact) artifact="${2:?missing value}"; shift ;;
    --output) output="${2:?missing value}"; shift ;;
    --update-workflow) update_workflow=1 ;;
    --no-wait) wait_for=0 ;;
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

template="$script_dir/../templates/$workflow"
target=".github/workflows/$workflow"

mkdir -p .github/workflows
if [ ! -f "$target" ] || [ "$update_workflow" = "1" ]; then
  [ -f "$template" ] || { echo "error: no template for $workflow" >&2; exit 1; }
  cp "$template" "$target"
  echo "==> Added $target"
fi

git add -A
if git diff --cached --quiet; then
  echo "==> Nothing to commit"
else
  git commit -m "ci: build android apk" >/dev/null
fi

branch=$(git rev-parse --abbrev-ref HEAD)
default_branch=$(gh repo view --json defaultBranchRef -q .defaultBranchRef.name 2>/dev/null || echo "")
if [ -n "$default_branch" ] && [ "$branch" != "$default_branch" ]; then
  echo "!!  On '$branch', not the default branch '$default_branch'."
  echo "!!  The run starts from '$branch'; merge before relying on push triggers."
fi

echo "==> Pushing $branch"
git push -u origin "$branch" >/dev/null

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "==> Triggering $workflow"
for _ in $(seq 1 10); do
  gh workflow run "$workflow" --ref "$branch" 2>/dev/null && break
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
  echo "error: CI build failed" >&2
  exit 1
fi

if [ -z "$output" ]; then
  if [ -d /sdcard/Download ] && [ -w /sdcard/Download ]; then
    output="/sdcard/Download"
  else
    output="./apk-output"
  fi
fi
mkdir -p "$output"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
gh run download "$run_id" --name "$artifact" --dir "$tmp"

apk=$(find "$tmp" -name '*.apk' | head -1)
[ -n "$apk" ] || { echo "error: artifact '$artifact' contains no APK" >&2; exit 1; }

cp "$apk" "$output/"
echo "==> APK ready: $output/$(basename "$apk")"

if command -v omalauncher >/dev/null 2>&1; then
  omalauncher notify "APK ready" "$(basename "$apk") is in $output" >/dev/null 2>&1 || true
fi
