#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

skill="$ROOT/SKILL.md"

assert_file "$skill" "SKILL.md exists"

first=$(head -1 "$skill")
assert_eq "$first" "---" "frontmatter: opens with ---"

frontmatter=$(awk 'NR==1 && /^---$/{inside=1; next} inside && /^---$/{exit} inside' "$skill")
assert_contains "$frontmatter" "name:" "frontmatter: has a name"
assert_contains "$frontmatter" "description:" "frontmatter: has a description"

id=$(basename "$ROOT")
if printf '%s' "$id" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$'; then
  pass "id: '$id' is kebab-case"
else
  fail "id: '$id' is not kebab-case"
fi

# Every path the skill points at must exist.
missing=0
for path in $(grep -oE '(scripts|templates|references)/[A-Za-z0-9._-]+' "$skill" | sort -u); do
  if [ -f "$ROOT/$path" ]; then
    pass "reference exists: $path"
  else
    fail "reference missing: $path"
    missing=1
  fi
done
[ "$missing" -eq 0 ] || true

# Scripts must be executable and answer --help.
for script in "$ROOT"/scripts/*.sh; do
  name=$(basename "$script")
  if [ -x "$script" ]; then
    pass "executable: $name"
  else
    fail "not executable: $name"
  fi
  bash "$script" --help >/dev/null 2>&1
  assert_status $? 0 "help: $name"
done

# No leftover placeholder text.
assert_not_contains "$(cat "$skill")" "TODO" "SKILL.md: no TODOs"
assert_not_contains "$(cat "$skill")" "TBD" "SKILL.md: no TBDs"

# Everything referenced from the README exists too (tests/ paths belong to consuming repos).
for path in $(grep -oE '(scripts|templates|references)/[A-Za-z0-9._-]+' "$ROOT/README.md" | sort -u); do
  if [ -e "$ROOT/$path" ]; then
    pass "readme reference exists: $path"
  else
    fail "readme reference missing: $path"
  fi
done

finish
