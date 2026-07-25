#!/usr/bin/env bash
#
# validate_schemas.sh
#
# Regression test for the repository's JSON Schema artifacts (design doc
# section 7, appendix B; mcp/schemas/*.json, managed/settings/*.json,
# plugins/*/.claude-plugin/plugin.json).
#
# Checks performed:
#   (a) Every target file parses as JSON.
#   (b) Every schema under mcp/schemas/ is a valid Draft 2020-12 schema
#       (jsonschema's check_schema), whether the schema lives at the file's
#       top level (evidence-envelope.schema.json, approval-claim.schema.json)
#       or nested under "inputSchema" (the MCP tool definition files).
#   (c) Sample payloads modeled on the design doc's evidence envelope and
#       approval claim examples validate successfully against
#       evidence-envelope.schema.json and approval-claim.schema.json.
#
# If python3's jsonschema module is not installed, checks (b) and (c) are
# skipped (with an explicit SKIP message) rather than failing the suite;
# check (a) still runs, since it only needs the standard library.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"

if ! command -v python3 >/dev/null 2>&1; then
  echo "FAIL: python3 is required to run tests/schemas/validate_schemas.sh" >&2
  exit 1
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

PY_SCRIPT="$WORK_DIR/validate_schemas.py"

cat > "$PY_SCRIPT" <<'PYEOF'
import glob
import json
import os
import sys

root = sys.argv[1]
fail = False


def ok(msg):
    print(f"OK: {msg}")


def bad(msg):
    global fail
    print(f"FAIL: {msg}", file=sys.stderr)
    fail = True


def skip(msg):
    print(f"SKIP: {msg}")


# --- (a) JSON parse check --------------------------------------------------
targets = []
targets += sorted(glob.glob(os.path.join(root, "mcp/schemas/*.json")))
targets += sorted(glob.glob(os.path.join(root, "managed/settings/*.json")))
targets += sorted(glob.glob(os.path.join(root, "plugins/*/.claude-plugin/plugin.json")))

if not targets:
    bad("no target JSON files found under mcp/schemas, managed/settings, plugins/*/.claude-plugin")

parsed = {}
for path in targets:
    rel = os.path.relpath(path, root)
    try:
        with open(path, encoding="utf-8") as fh:
            parsed[path] = json.load(fh)
        ok(f"valid JSON: {rel}")
    except Exception as exc:  # noqa: BLE001 - report any parse error as a failure
        bad(f"invalid JSON: {rel} ({exc})")

# --- (b) / (c) require jsonschema ------------------------------------------
try:
    from jsonschema import Draft202012Validator
    have_jsonschema = True
except ImportError:
    have_jsonschema = False

if not have_jsonschema:
    skip(
        "python3 'jsonschema' module not found; skipping Draft 2020-12 "
        "check_schema and example payload validation (JSON parse check above "
        "still ran)"
    )
else:
    # (b) Draft 2020-12 check_schema for every mcp/schemas/*.json file.
    for path in sorted(glob.glob(os.path.join(root, "mcp/schemas/*.json"))):
        rel = os.path.relpath(path, root)
        if path not in parsed:
            # Already reported as invalid JSON above; nothing more to check.
            continue
        doc = parsed[path]
        schema = doc if isinstance(doc, dict) and "$schema" in doc else doc.get("inputSchema")
        if not isinstance(schema, dict):
            bad(f"no schema object found (top-level $schema or inputSchema) in {rel}")
            continue
        try:
            Draft202012Validator.check_schema(schema)
            ok(f"Draft 2020-12 check_schema passed: {rel}")
        except Exception as exc:  # noqa: BLE001
            bad(f"check_schema failed for {rel}: {exc}")

    # (c) Sample payloads modeled on the design doc's examples (section 7.3
    # evidence envelope, section 7.4 approval claim).
    examples = {
        "mcp/schemas/evidence-envelope.schema.json": {
            "request_id": "evt_example0001",
            "target": {
                "environment": "production",
                "account": "example-account-alias",
                "resource": "service/example-checkout-svc",
            },
            "source": "cloud-logging",
            "observed_at": "2026-07-25T12:34:56Z",
            "window": {
                "start": "2026-07-25T12:00:00Z",
                "end": "2026-07-25T12:34:56Z",
            },
            "query_hash": "sha256:" + "a" * 64,
            "revision": "example-deploy-revision-123",
            "result": {"summary": "Synthetic example result for schema validation only."},
            "truncated": False,
            "redactions": ["credential-pattern"],
            "trust_level": "internal-data",
        },
        "mcp/schemas/approval-claim.schema.json": {
            "proposal_id": "chg_example0001",
            "proposal_digest": "sha256:" + "b" * 64,
            "target": {
                "environment": "production",
                "resource": "service/example-checkout-svc",
            },
            "operation": "restart_rollout",
            "expected_revision": "example-rev-123",
            "approved_by": ["example-user-a", "example-user-b"],
            "expires_at": "2026-07-25T13:00:00Z",
            "nonce": "example-one-time-nonce-0001",
        },
    }

    for rel_schema, payload in examples.items():
        path = os.path.join(root, rel_schema)
        if not os.path.exists(path):
            bad(f"expected schema file missing: {rel_schema}")
            continue
        with open(path, encoding="utf-8") as fh:
            schema = json.load(fh)
        try:
            Draft202012Validator(schema).validate(payload)
            ok(f"example payload validates against {rel_schema}")
        except Exception as exc:  # noqa: BLE001
            bad(f"example payload failed validation against {rel_schema}: {exc}")

sys.exit(1 if fail else 0)
PYEOF

if python3 "$PY_SCRIPT" "$ROOT_DIR"; then
  echo "schema validation tests passed"
else
  echo "schema validation tests FAILED" >&2
  exit 1
fi
