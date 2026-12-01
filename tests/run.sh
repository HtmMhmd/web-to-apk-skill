#!/usr/bin/env bash
# Run every test file. No dependencies beyond bash, git and node.
set -u

here=$(cd "$(dirname "$0")" && pwd)
status=0

for test_file in "$here"/test_*.sh; do
  echo "== $(basename "$test_file" .sh)"
  if ! bash "$test_file"; then
    status=1
  fi
done

echo
if [ "$status" -eq 0 ]; then
  echo "ALL TESTS PASSED"
else
  echo "TESTS FAILED"
fi
exit "$status"
