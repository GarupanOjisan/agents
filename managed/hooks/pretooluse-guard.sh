#!/usr/bin/env bash
#
# pretooluse-guard.sh
#
# Deterministic PreToolUse hook example for Claude Code Managed Settings.
# Reads the PreToolUse hook JSON payload from stdin, inspects tool_name and
# the associated command / file path, and denies (exit 2, reason on stderr)
# when a hard-coded high-risk pattern matches. Everything else is allowed
# (exit 0).
#
# Design doc references: section 6.4 (Hooks), section 9 (threats
# T-02 Credential exfiltration, T-03 Tool misuse, T-12 Policy bypass).
#
# IMPORTANT - read managed/hooks/README.md before using this in production:
#   - This is a deterministic, regex-based guard. It is ONE layer of
#     defense-in-depth, not the sole enforcement boundary. It MUST be
#     combined with real cloud IAM, Kubernetes RBAC, and MCP gateway
#     allowlists (design doc 6.4: "regexによるcommand denyだけを最終境界と
#     しない").
#   - A hook "allow" decision can NEVER override a managed deny/ask rule
#     configured in Managed Settings; this script only ever ADDS deny/ask
#     decisions on top of managed policy, it cannot loosen it.
#   - The pattern lists below are illustrative examples, not an exhaustive
#     denylist. Review and extend them for your environment before
#     production use, and keep them under code-owner review.
set -euo pipefail

fail_closed() {
  local reason="$1"
  echo "pretooluse-guard: DENY (fail-closed) - ${reason}" >&2
  exit 2
}

deny() {
  local reason="$1"
  echo "pretooluse-guard: DENY - ${reason}" >&2
  exit 2
}

# Fail closed: if required tooling is missing, we cannot safely evaluate the
# request, so we deny rather than silently allow (SEC-03 Fail closed).
if ! command -v jq >/dev/null 2>&1; then
  fail_closed "jq is required but was not found on PATH"
fi

payload="$(cat)"

if ! printf '%s' "${payload}" | jq -e . >/dev/null 2>&1; then
  fail_closed "PreToolUse payload was not valid JSON"
fi

tool_name="$(printf '%s' "${payload}" | jq -r '.tool_name // empty')"
command_str="$(printf '%s' "${payload}" | jq -r '.tool_input.command // empty')"
file_path="$(printf '%s' "${payload}" | jq -r '.tool_input.file_path // .tool_input.path // empty')"

# --- 1. Destructive / high-blast-radius commands ---------------------------
# Only inspect command text for tools that actually execute shell commands.
if [ "${tool_name}" = "Bash" ] && [ -n "${command_str}" ]; then
  danger_patterns=(
    'kubectl[[:space:]]+delete'
    'kubectl[[:space:]]+[^|;&]*--force'
    'terraform[[:space:]]+apply'
    'terraform[[:space:]]+destroy'
    'aws[[:space:]]+iam[[:space:]]+create-access-key'
    'aws[[:space:]]+iam[[:space:]]+attach-(user|role|group)-policy'
    'aws[[:space:]]+iam[[:space:]]+put-(user|role|group)-policy'
    'aws[[:space:]]+iam[[:space:]]+create-policy-version'
    'aws[[:space:]]+iam[[:space:]]+update-assume-role-policy'
    'aws[[:space:]]+iam[[:space:]]+delete-'
    'rm[[:space:]]+-[a-zA-Z]*r[a-zA-Z]*f[a-zA-Z]*'
    'rm[[:space:]]+-[a-zA-Z]*f[a-zA-Z]*r[a-zA-Z]*'
    ':\(\)\{[[:space:]]*:.*\};[[:space:]]*:'
  )

  for pattern in "${danger_patterns[@]}"; do
    if printf '%s' "${command_str}" | grep -Eiq -- "${pattern}"; then
      deny "command matched high-risk pattern (${pattern}): ${command_str}"
    fi
  done

  # --- 2. Credential path access via shell commands -------------------------
  # NOTE: the '$HOME/...' entries below are literal grep regex patterns
  # matching the two-character text "$H", not shell parameter expansion, so
  # they are intentionally single-quoted (shellcheck disable=SC2016).
  # shellcheck disable=SC2016
  credential_cmd_patterns=(
    '(^|[^A-Za-z0-9_])~?/?\.aws(/|$|[^A-Za-z0-9_])'
    '\$HOME/\.aws'
    '(^|[^A-Za-z0-9_])~?/?\.ssh(/|$|[^A-Za-z0-9_])'
    '\$HOME/\.ssh'
    '(^|[^A-Za-z0-9_])\.env($|[^A-Za-z0-9_])'
    'id_rsa'
    'id_ed25519'
    '\.pem($|[^A-Za-z0-9_])'
    '/etc/shadow'
    'credentials\.json'
  )

  for pattern in "${credential_cmd_patterns[@]}"; do
    if printf '%s' "${command_str}" | grep -Eiq -- "${pattern}"; then
      deny "command references a credential path (${pattern}): ${command_str}"
    fi
  done
fi

# --- 3. Credential path access via file read/write/edit tools --------------
if [ -n "${file_path}" ]; then
  case "${tool_name}" in
    Read|Write|Edit|NotebookEdit)
      credential_path_patterns=(
        '(^|/)\.aws(/|$)'
        '(^|/)\.ssh(/|$)'
        '(^|/)\.env($|\.[A-Za-z0-9_]+$)'
        'id_rsa$'
        'id_ed25519$'
        '\.pem$'
        '(^|/)credentials\.json$'
        '(^|/)\.netrc$'
      )
      for pattern in "${credential_path_patterns[@]}"; do
        if printf '%s' "${file_path}" | grep -Eiq -- "${pattern}"; then
          deny "file path matched credential path pattern (${pattern}): ${file_path}"
        fi
      done
      ;;
    *)
      ;;
  esac
fi

# Default: allow. An "allow" here never overrides a managed deny/ask rule
# configured elsewhere (see managed/hooks/README.md).
exit 0
