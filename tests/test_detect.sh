#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

detect="$ROOT/scripts/detect.sh"

out=$(bash "$detect" "$ROOT/tests/fixtures/vite-app")
assert_contains "$out" "framework   vite" "vite: framework"
assert_contains "$out" "webDir      dist" "vite: webDir"
assert_contains "$out" "capacitor-static" "vite: strategy"

out=$(bash "$detect" "$ROOT/tests/fixtures/next-app")
assert_contains "$out" "framework   next" "next: framework"
assert_contains "$out" "webDir      out" "next: default webDir"
assert_contains "$out" "static-export-or-remote-shell" "next: strategy"

out=$(bash "$detect" "$ROOT/tests/fixtures/express-app")
assert_contains "$out" "server deps express" "express: server dependency"
assert_contains "$out" "split-or-remote-shell" "express: strategy"
assert_contains "$out" "An APK cannot run it" "express: warns about Node"

out=$(bash "$detect" "$ROOT/tests/fixtures/static-www")
assert_contains "$out" "webDir      www  (exists)" "static: webDir exists"
assert_contains "$out" "plain html" "static: no framework"

out=$(bash "$detect" "$ROOT/tests/fixtures/electron-app")
assert_contains "$out" "Electron" "electron: note"

json=$(bash "$detect" --json "$ROOT/tests/fixtures/express-app")
printf '%s' "$json" | node -e '
let raw = ""
process.stdin.on("data", (d) => { raw += d })
process.stdin.on("end", () => {
  const r = JSON.parse(raw)
  if (r.strategy !== "split-or-remote-shell") process.exit(1)
  if (!r.serverDeps.includes("express")) process.exit(1)
  if (r.webDir !== "dist") process.exit(1)
})'
assert_status $? 0 "json: parseable and correct"

mkdir -p "$tmp/empty"
bash "$detect" "$tmp/empty" >/dev/null 2>&1
assert_status $? 1 "missing package.json exits 1"

bash "$detect" --nope "$ROOT/tests/fixtures/vite-app" >/dev/null 2>&1
assert_status $? 2 "unknown option exits 2"

finish
