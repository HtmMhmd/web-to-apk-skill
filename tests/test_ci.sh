#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

shim="$tmp/shim"
mkdir -p "$shim"
cp "$ROOT"/tests/helpers/shim/* "$shim/"
chmod +x "$shim"/*
export PATH="$shim:$PATH"
export GH_LOG="$tmp/gh.log"
: > "$GH_LOG"

# A real git repo with a local bare remote: pushes work without network.
proj="$tmp/proj"
mkdir -p "$proj"
cp -r "$ROOT/tests/fixtures/vite-app/." "$proj/"
git init -q --bare -b main "$tmp/remote.git"
(
  cd "$proj" || exit 1
  git init -q -b main
  git config user.email test@example.com
  git config user.name Test
  git remote add origin "$tmp/remote.git"
  git add -A
  git commit -qm init
)

# --- ci-build: happy path ---------------------------------------------------
out=$(bash "$ROOT/scripts/ci-build.sh" "$proj" --output "$tmp/out" 2>&1)
assert_status $? 0 "ci-build: exit 0"
assert_file "$proj/.github/workflows/android-build.yml" "ci-build: installs workflow"
assert_file "$tmp/out/app-debug.apk" "ci-build: downloads the APK"
log=$(cat "$GH_LOG")
assert_contains "$log" "workflow run android-build.yml" "ci-build: triggers workflow"
assert_contains "$log" "run download" "ci-build: downloads artifact"
git --git-dir="$tmp/remote.git" log --oneline main -1 >/dev/null 2>&1
assert_status $? 0 "ci-build: pushed to the remote"

# --- ci-build: failing run --------------------------------------------------
out=$(GH_WATCH_STATUS=1 bash "$ROOT/scripts/ci-build.sh" "$proj" --output "$tmp/out2" 2>&1)
assert_status $? 1 "ci-build: failed run exits 1"
assert_contains "$out" "CI build failed" "ci-build: reports failure"
assert_contains "$out" "fake failure log" "ci-build: prints the failing log"

# --- ci-build: guards -------------------------------------------------------
out=$(GH_AUTH_STATUS=1 bash "$ROOT/scripts/ci-build.sh" "$proj" 2>&1)
assert_status $? 1 "ci-build: unauthenticated gh exits 1"
assert_contains "$out" "gh auth login" "ci-build: tells you to log in"

mkdir -p "$tmp/nogit"
out=$(bash "$ROOT/scripts/ci-build.sh" "$tmp/nogit" 2>&1)
assert_status $? 1 "ci-build: non-repo exits 1"
assert_contains "$out" "not inside a git repo" "ci-build: explains why"

# --- ci-run: emulator run ---------------------------------------------------
: > "$GH_LOG"
out=$(bash "$ROOT/scripts/ci-run.sh" "$proj" --emulator --output "$tmp/shots" 2>&1)
assert_status $? 0 "ci-run: exit 0"
assert_file "$proj/.github/workflows/app-ci.yml" "ci-run: installs workflow"
log=$(cat "$GH_LOG")
assert_contains "$log" "workflow run app-ci.yml" "ci-run: triggers workflow"
assert_contains "$log" "-f emulator=true" "ci-run: asks for the emulator"
assert_file "$tmp/shots/app-debug.apk" "ci-run: downloads the APK"
assert_file "$tmp/shots/web.png" "ci-run: downloads the web screenshot"
assert_file "$tmp/shots/emulator.png" "ci-run: downloads the emulator screenshot"

# --- ci-run: no-wait, invoked through a relative path ----------------------
out=$(cd "$ROOT" && bash scripts/ci-run.sh "$proj" --no-wait 2>&1)
assert_status $? 0 "ci-run: --no-wait exits 0"
assert_contains "$out" "not waiting" "ci-run: --no-wait says so"

finish
