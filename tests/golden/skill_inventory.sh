#!/usr/bin/env bash
#
# skill_inventory.sh
#
# Structural regression test for every plugins/*/skills/*/SKILL.md file
# (design doc section 6.2 Skills, section 12.1 Release artifact: Skill
# content hash / trigger-non-trigger / golden assertions).
#
# Verifies that each SKILL.md:
#   - has a leading YAML frontmatter block (--- ... ---)
#   - declares a non-empty "name" and "description" in that frontmatter
#   - has a "name" that is unique across the whole repository
#
# This is a prerequisite for the golden assertions described in
# tests/golden/README.md: trigger precision can only be evaluated
# meaningfully if every Skill has a description to derive trigger phrases
# from, and if Skill names don't collide.
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
FAIL=0

mapfile -d '' -t skill_files < <(find "$ROOT_DIR/plugins" -type f -name 'SKILL.md' -print0 | sort -z)

if [ "${#skill_files[@]}" -eq 0 ]; then
  echo "FAIL: no SKILL.md files found under plugins/" >&2
  exit 1
fi

extract_frontmatter() {
  # Prints only the YAML frontmatter block (the lines strictly between the
  # first two lines that are exactly "---").
  awk '
    NR == 1 && $0 == "---" { in_fm = 1; next }
    in_fm && $0 == "---" { exit }
    in_fm { print }
  ' "$1"
}

declare -A seen_names

for f in "${skill_files[@]}"; do
  rel="${f#"$ROOT_DIR"/}"
  fm="$(extract_frontmatter "$f")"

  if [ -z "$fm" ]; then
    echo "FAIL: $rel has no YAML frontmatter (expected a leading '---' block)" >&2
    FAIL=1
    continue
  fi

  name="$(printf '%s\n' "$fm" | sed -n 's/^name:[[:space:]]*//p' | head -n1)"
  description="$(printf '%s\n' "$fm" | sed -n 's/^description:[[:space:]]*//p' | head -n1)"

  if [ -z "$name" ]; then
    echo "FAIL: $rel frontmatter is missing 'name'" >&2
    FAIL=1
  fi
  if [ -z "$description" ]; then
    echo "FAIL: $rel frontmatter is missing 'description'" >&2
    FAIL=1
  fi

  if [ -n "$name" ]; then
    if [ -n "${seen_names[$name]+x}" ]; then
      echo "FAIL: duplicate skill name '$name' in $rel (already used by ${seen_names[$name]})" >&2
      FAIL=1
    else
      seen_names[$name]="$rel"
    fi
  fi

  if [ -n "$name" ] && [ -n "$description" ]; then
    echo "OK: $rel (name=$name)"
  fi
done

if [ "$FAIL" -ne 0 ]; then
  echo "skill inventory checks FAILED" >&2
  exit 1
fi

echo "skill inventory checks passed (${#skill_files[@]} SKILL.md files, all names unique)"
