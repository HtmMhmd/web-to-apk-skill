#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

build="$ROOT/templates/android-build.yml"
ci="$ROOT/templates/app-ci.yml"

# --- structure (needs PyYAML; skipped elsewhere) ----------------------------
if python3 -c 'import yaml' 2>/dev/null; then
  python3 - "$build" "$ci" <<'PY'
import sys
import yaml

with open(sys.argv[1]) as fh:
    build = yaml.safe_load(fh)
with open(sys.argv[2]) as fh:
    ci = yaml.safe_load(fh)


def triggers(workflow):
    return workflow.get('on', workflow.get(True, {}))


def steps(job):
    return job.get('steps', [])


def uses(step):
    return step.get('uses', '')


build_on = triggers(build)
assert 'workflow_dispatch' in build_on, 'android-build: no workflow_dispatch'
assert 'push' in build_on, 'android-build: no push trigger'

apk_steps = steps(build['jobs']['apk'])
all_uses = [uses(step) for step in apk_steps]
assert any(u.startswith('actions/checkout@') for u in all_uses), 'android-build: no checkout'
assert any(u.startswith('actions/setup-java@') for u in all_uses), 'android-build: no java'
assert any(u.startswith('actions/upload-artifact@') for u in all_uses), 'android-build: no upload'
assert not any('setup-android' in u for u in all_uses), 'android-build: setup-android is broken, remove it'
text = open(sys.argv[1]).read()
assert 'assembleDebug' in text, 'android-build: no assembleDebug'
assert 'app-debug-apk' in text, 'android-build: artifact not named app-debug-apk'
assert 'platforms;android-$sdk.0' in text, 'android-build: no minor-SDK fallback'

jobs = ci['jobs']
assert set(jobs) >= {'apk', 'web', 'emulator'}, 'app-ci: missing jobs'
assert 'inputs.emulator' in jobs['emulator']['if'], 'app-ci: emulator job not gated on input'
ci_text = open(sys.argv[2]).read()
assert 'playwright install' in ci_text, 'app-ci: no playwright'
assert 'android-emulator-runner' in ci_text, 'app-ci: no emulator runner'
assert '99-kvm4all.rules' in ci_text, 'app-ci: KVM udev rule missing'
assert 'disable-linux-hw-accel: false' in ci_text, 'app-ci: hardware acceleration not forced'
assert 'APP_ID=$APP_ID' in ci_text, 'app-ci: applicationId not exported to the emulator script'
assert 'web-smoke' in ci_text, 'app-ci: no web artifact'
assert 'emulator-screenshot' in ci_text, 'app-ci: no emulator artifact'
print('yaml ok')
PY
  assert_status $? 0 "workflows: structure"
else
  echo "  skip workflow structure (PyYAML not installed)"
fi

# --- the smoke runner embedded in the workflow must parse -------------------
awk '/cat > \.ci-smoke\.mjs/{flag=1;next} /^ *SMOKE *$/{flag=0} flag' "$ci" \
  | sed 's/^          //' > "$tmp/smoke.mjs"

if [ -s "$tmp/smoke.mjs" ]; then
  pass "smoke runner: extracted from workflow"
else
  fail "smoke runner: extraction failed"
fi

node --check "$tmp/smoke.mjs" >/dev/null 2>&1
assert_status $? 0 "smoke runner: valid JavaScript"

assert_contains "$(cat "$tmp/smoke.mjs")" "page.screenshot" "smoke runner: takes a screenshot"
assert_contains "$(cat "$tmp/smoke.mjs")" "tests/app-smoke.mjs" "smoke runner: supports a project hook"
assert_contains "$(cat "$tmp/smoke.mjs")" "pageerror" "smoke runner: catches JS errors"

# --- safety checks ----------------------------------------------------------
assert_not_contains "$(cat "$build")" "uses: android-actions/setup-android" "android-build: no broken action"
assert_contains "$(cat "$build")" "concurrency:" "android-build: cancels duplicate runs"

finish
