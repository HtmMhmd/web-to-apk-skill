#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

shim="$tmp/shim"
mkdir -p "$shim"
cp "$ROOT"/tests/helpers/shim/* "$shim/"
chmod +x "$shim"/*
export SHIM_LOG="$tmp/shim.log"
export PATH="$shim:$PATH"

init="$ROOT/scripts/init-capacitor.sh"

new_project() {
  local target="$tmp/$1"
  cp -r "$ROOT/tests/fixtures/$2" "$target"
  echo "$target"
}

# --- happy path -------------------------------------------------------------
p=$(new_project happy vite-app)
mkdir -p "$p/dist"
echo '<h1>x</h1>' > "$p/dist/index.html"
: > "$SHIM_LOG"

out=$(bash "$init" "$p" com.example.demo "Demo App" dist 2>&1)
assert_status $? 0 "happy: exit 0"
assert_file "$p/capacitor.config.json" "happy: writes json config"
conf=$(cat "$p/capacitor.config.json")
assert_contains "$conf" '"appId": "com.example.demo"' "happy: appId"
assert_contains "$conf" '"webDir": "dist"' "happy: webDir"
assert_contains "$(cat "$SHIM_LOG")" "cap add android" "happy: adds platform"
assert_contains "$(cat "$SHIM_LOG")" "cap sync android" "happy: syncs assets"
assert_contains "$out" "Next:" "happy: prints next steps"

# --- build output not present ----------------------------------------------
p=$(new_project noweb vite-app)
: > "$SHIM_LOG"
out=$(bash "$init" "$p" com.example.noweb "No Web" dist 2>&1)
assert_status $? 0 "noweb: exit 0"
assert_not_contains "$(cat "$SHIM_LOG")" "cap sync" "noweb: skips sync"
assert_contains "$out" "does not exist yet" "noweb: warns"

# --- validation -------------------------------------------------------------
p=$(new_project invalid vite-app)
out=$(bash "$init" "$p" app "X" dist 2>&1)
assert_status $? 1 "invalid: one-segment appId rejected"
assert_contains "$out" "must look like com.example.app" "invalid: explains format"

out=$(bash "$init" "$p" com.example.class "X" dist 2>&1)
assert_status $? 1 "invalid: reserved word rejected"
assert_contains "$out" "reserved Java word" "invalid: names the reason"

out=$(bash "$init" "$p" com.example.app "A & B" dist 2>&1)
assert_status $? 1 "invalid: appName with & rejected"

out=$(bash "$init" "$p" com.example.app "Name" /android 2>&1)
assert_status $? 1 "invalid: absolute webDir rejected"

bash "$init" >/dev/null 2>&1
assert_status $? 2 "invalid: missing arguments exit 2"

# --- existing config is preserved ------------------------------------------
p=$(new_project existing vite-app)
mkdir -p "$p/dist"
printf '%s\n' '{"appId":"com.keep.me","appName":"Keep","webDir":"dist"}' > "$p/capacitor.config.json"
out=$(bash "$init" "$p" com.example.other "Other" dist 2>&1)
assert_status $? 0 "existing: exit 0"
assert_contains "$(cat "$p/capacitor.config.json")" 'com.keep.me' "existing: config untouched"
assert_contains "$out" "Keeping existing" "existing: says so"

# --- TypeScript projects get a .ts config ----------------------------------
p=$(new_project ts ts-app)
out=$(bash "$init" "$p" com.example.ts "TS App" dist 2>&1)
assert_status $? 0 "ts: exit 0"
assert_file "$p/capacitor.config.ts" "ts: writes ts config"
assert_contains "$(cat "$p/capacitor.config.ts")" "com.example.ts" "ts: appId"

# --- dry run changes nothing ------------------------------------------------
p=$(new_project dry vite-app)
mkdir -p "$p/dist"
: > "$SHIM_LOG"
out=$(bash "$init" --dry-run "$p" com.example.dry "Dry" dist 2>&1)
assert_status $? 0 "dry: exit 0"
if [ -f "$p/capacitor.config.json" ]; then fail "dry: wrote a config"; else pass "dry: wrote no config"; fi
assert_eq "$(cat "$SHIM_LOG")" "" "dry: ran no commands"
assert_contains "$out" "DRY:" "dry: shows the plan"

# --- --no-install still scaffolds ------------------------------------------
p=$(new_project noinstall vite-app)
mkdir -p "$p/dist"
: > "$SHIM_LOG"
( cd "$ROOT" && bash scripts/init-capacitor.sh --no-install "$p" com.example.ni "No Install" dist >/dev/null 2>&1 )
assert_not_contains "$(cat "$SHIM_LOG")" "npm install" "no-install: skips install"
assert_contains "$(cat "$SHIM_LOG")" "cap add android" "no-install: adds platform"

# --- package manager detection ---------------------------------------------
p=$(new_project pnpm vite-app)
touch "$p/pnpm-lock.yaml"
mkdir -p "$p/dist"
out=$(bash "$init" --dry-run "$p" com.example.pnpm "PNPM" dist 2>&1)
assert_contains "$out" "(pnpm)" "detects pnpm"

finish
