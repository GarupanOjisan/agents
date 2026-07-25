#!/usr/bin/env bash
#
# run_all.sh
#
# Thin runner that executes this repository's test suites in order and
# aggregates the result. Each suite is a self-contained script that exits
# 0 on pass (which may include internally-reported SKIPs for missing
# optional tooling such as jq or python3's jsonschema module) and non-zero
# on failure. This runner does not stop at the first failure; it runs every
# suite and reports a summary at the end.
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

suite_names=(
  "install_scope"
  "schemas"
  "hooks"
  "golden"
)
suite_paths=(
  "$ROOT_DIR/tests/install_scope.sh"
  "$ROOT_DIR/tests/schemas/validate_schemas.sh"
  "$ROOT_DIR/tests/hooks/test_pretooluse_guard.sh"
  "$ROOT_DIR/tests/golden/skill_inventory.sh"
)

overall=0
results=()

for i in "${!suite_names[@]}"; do
  name="${suite_names[$i]}"
  path="${suite_paths[$i]}"
  echo "===== running: ${name} (${path#"$ROOT_DIR"/}) ====="
  if bash "$path"; then
    results+=("PASS  ${name}")
  else
    results+=("FAIL  ${name}")
    overall=1
  fi
  echo
done

echo "===== summary ====="
for line in "${results[@]}"; do
  echo "${line}"
done

exit "${overall}"
