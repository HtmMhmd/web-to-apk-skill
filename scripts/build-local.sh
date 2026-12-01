#!/usr/bin/env bash
# Build the APK on this machine. Requires a JDK 17+ and an Android SDK; on hosts without
# one (ARM Linux, this phone) use ci-build.sh instead.
#
# Usage: build-local.sh [project-dir] [--release|--bundle|--debug]
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

usage() { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; }

dir="."
task="assembleDebug"
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    --release) task="assembleRelease" ;;
    --bundle) task="bundleRelease" ;;
    --debug) task="assembleDebug" ;;
    -*) echo "error: unknown option $arg" >&2; exit 2 ;;
    *) dir="$arg" ;;
  esac
done

[ -d "$dir/android" ] || { echo "error: no android/ project in $dir; run init-capacitor.sh first" >&2; exit 1; }
[ -x "$dir/android/gradlew" ] || { echo "error: $dir/android/gradlew missing or not executable" >&2; exit 1; }

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$sdk" ] && [ -f "$dir/android/local.properties" ]; then
  sdk=$(sed -n 's/^sdk\.dir=//p' "$dir/android/local.properties")
fi

if [ -z "$sdk" ] || [ ! -d "$sdk" ]; then
  cat >&2 <<EOF
error: no Android SDK found (set ANDROID_HOME or android/local.properties sdk.dir).

This machine cannot build Android apps locally:
  - Google publishes no linux-aarch64 build-tools or cmdline-tools
  - a Gradle build needs a JDK plus roughly 2 GB of free RAM

Use the CI build instead:
  bash "$script_dir/ci-build.sh" "$dir"
EOF
  exit 1
fi

java_major=$(java -version 2>&1 | sed -n 's/.*version "\([0-9]*\).*/\1/p' | head -1)
[ -n "$java_major" ] || { echo "error: java not found; install JDK 17 or newer" >&2; exit 1; }
if [ "$java_major" -lt 17 ]; then
  echo "error: JDK $java_major is too old; Capacitor needs 17+" >&2
  exit 1
fi

echo "==> Building $task with SDK $sdk (JDK $java_major)"
cd "$dir/android"
./gradlew "$task" --no-daemon

case "$task" in
  bundleRelease) outdir="app/build/outputs/bundle/release"; ext="aab" ;;
  assembleRelease) outdir="app/build/outputs/apk/release"; ext="apk" ;;
  *) outdir="app/build/outputs/apk/debug"; ext="apk" ;;
esac

found=$(find "$outdir" -maxdepth 1 -name "*.$ext" 2>/dev/null | head -1)
if [ -n "$found" ]; then
  echo "==> Output: $(pwd)/$found"
else
  echo "error: build finished but no .$ext in $outdir" >&2
  exit 1
fi
