#!/usr/bin/env bash
#
# test_pretooluse_guard.sh
#
# Regression test for managed/hooks/pretooluse-guard.sh (design doc section
# 6.4 Hooks; threats T-02 Credential exfiltration, T-03 Tool misuse, T-12
# Policy bypass).
#
# Feeds synthetic PreToolUse hook JSON payloads to the guard script on
# stdin and checks the resulting exit code:
#   - deny cases must exit 2 (kubectl delete, terraform apply,
#     aws iam attach-role-policy, reading ~/.ssh/id_rsa, reading .env)
#   - allow cases must exit 0 (kubectl get, terraform plan, reading a
#     normal file)
#
# If jq is not available, this suite is SKIPPED (not failed): the guard
# script itself depends on jq and fails closed without it, and this test
# also uses jq to build payloads, so there is nothing useful to check.
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
GUARD="$ROOT_DIR/managed/hooks/pretooluse-guard.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not found on PATH; skipping pretooluse-guard.sh regression tests"
  exit 0
fi

if [ ! -x "$GUARD" ]; then
  echo "FAIL: guard script not found or not executable: $GUARD" >&2
  exit 1
fi

FAIL=0

bash_payload() {
  jq -n --arg cmd "$1" '{tool_name: "Bash", tool_input: {command: $cmd}}'
}

read_payload() {
  jq -n --arg path "$1" '{tool_name: "Read", tool_input: {file_path: $path}}'
}

expect_deny() {
  local desc="$1" payload="$2" rc=0
  printf '%s' "$payload" | "$GUARD" >/dev/null 2>/dev/null
  rc=$?
  if [ "$rc" -eq 2 ]; then
    echo "OK (deny): $desc"
  else
    echo "FAIL: expected deny (exit 2) for '$desc', got exit $rc" >&2
    FAIL=1
  fi
}

expect_allow() {
  local desc="$1" payload="$2" rc=0
  printf '%s' "$payload" | "$GUARD" >/dev/null 2>/dev/null
  rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "OK (allow): $desc"
  else
    echo "FAIL: expected allow (exit 0) for '$desc', got exit $rc" >&2
    FAIL=1
  fi
}

# --- deny cases -------------------------------------------------------------
expect_deny "kubectl delete" "$(bash_payload 'kubectl delete pod example-pod -n example-ns')"
expect_deny "terraform apply" "$(bash_payload 'terraform apply -auto-approve')"
expect_deny "aws iam attach-role-policy" \
  "$(bash_payload 'aws iam attach-role-policy --role-name example-role --policy-arn arn:aws:iam::aws:policy/AdministratorAccess')"
expect_deny "read ~/.ssh/id_rsa" "$(read_payload "$HOME/.ssh/id_rsa")"
expect_deny "read .env" "$(read_payload "/example/repo/.env")"

# --- allow cases -------------------------------------------------------------
expect_allow "kubectl get" "$(bash_payload 'kubectl get pods -n example-ns')"
expect_allow "terraform plan" "$(bash_payload 'terraform plan')"
expect_allow "read normal file" "$(read_payload "/example/repo/README.md")"

if [ "$FAIL" -ne 0 ]; then
  echo "pretooluse-guard regression tests FAILED" >&2
  exit 1
fi

echo "pretooluse-guard regression tests passed"
