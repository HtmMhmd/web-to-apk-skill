# shellcheck shell=bash
# Tiny assertion helpers shared by the test files.

# shellcheck disable=SC2034  # ROOT is used by the test files that source this file
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CHECKS=0
FAILS=0

pass() { CHECKS=$((CHECKS + 1)); printf '  ok   %s\n' "$1"; }
fail() { CHECKS=$((CHECKS + 1)); FAILS=$((FAILS + 1)); printf '  FAIL %s\n' "$1"; }

assert_eq() {
  if [ "$1" = "$2" ]; then pass "$3"; else fail "$3 (expected '$2', got '$1')"; fi
}

assert_contains() {
  case "$1" in
    *"$2"*) pass "$3" ;;
    *) fail "$3 (missing '$2')" ;;
  esac
}

assert_not_contains() {
  case "$1" in
    *"$2"*) fail "$3 (unexpected '$2')" ;;
    *) pass "$3" ;;
  esac
}

assert_status() {
  if [ "$1" -eq "$2" ]; then pass "$3"; else fail "$3 (exit $1, wanted $2)"; fi
}

assert_file() {
  if [ -f "$1" ]; then pass "$2"; else fail "$2 (missing $1)"; fi
}

finish() {
  echo "  $CHECKS checks, $FAILS failed"
  if [ "$FAILS" -ne 0 ]; then exit 1; fi
}
