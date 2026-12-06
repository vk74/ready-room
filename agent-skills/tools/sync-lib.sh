#!/usr/bin/env bash
# version: 0.28.18
# Sync the canonical role-basic auth scripts into the vendored scripts/_lib
# copies of every dependent skill listed in skills.list, or verify them with
# --check. role-basic is the canonical source and is not a vendoring target.
# File: sync-lib.sh
#
# Changes in v0.28.18:
# - Dependent skills are read from skills.list. Blank lines and # comments
#   are ignored. role-basic stays the canonical source and is skipped.
#
# Changes in v0.28.13:
# - Canonical source is role-basic/scripts. role-basic is not a vendoring target.
# - Dropped role-auth, role-communications, and role-attachments from the dependent list.
# - Copied _lib scripts are mode 0755.
#
# Changes in v0.28.3:
# - Dependent skills: role-communications, role-service-admin, role-service-auditor, role-work-service-requests, role-work-manual-activities, role-work-approvals, role-work-acceptances.
#
# Changes in v1.5.1:
# - Renamed skills evi-* → role-*; sync/pack targets and lib script names updated (role-auth.sh / role-request.sh / role-setup.sh).
#
# Changes in v1.5.0:
# - Replaced role-admin-products-reader with role-admin-products-auditor.
# - Added role-admin-products-specialist to dependent skills list.
#
# Changes in v1.4.0:
# - Added role-admin-products-admin to dependent skills list.
#
# Changes in v1.3.0:
# - Added role-admin-products-editor to dependent skills list.
#
# Changes in v1.2.0:
# - Added role-admin-products-reader to dependent skills list.
#
# Changes in v1.1.0:
# - Added role-setup.sh to the synced lib files (env-file setup entry point).
#
# Changes in v1.0.0:
# - Initial sync/check tool. Canonical source: role-auth/scripts/. Targets:
#   role-kb-reader, role-kb-author, role-kb-admin, role-attachments scripts/_lib.
#
# Usage:
#   tools/sync-lib.sh            # copy canonical scripts into all _lib dirs
#   tools/sync-lib.sh --check    # exit 1 if any vendored copy is out of sync
#
# Dependent skill names are read from skills.list. role-basic is skipped.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CANONICAL_DIR="${SKILLS_ROOT}/role-basic/scripts"
LIB_FILES=(role-auth.sh role-request.sh role-setup.sh)
SKILLS=()

die() {
  printf 'sync-lib: %s\n' "$*" >&2
  exit 1
}

# Trim leading and trailing whitespace. Prints the result with no newline.
trim_ws() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

# Read skills.list into the global SKILLS array. Blank lines and # comments
# are ignored. Names are directory names: lowercase letters, digits, hyphens.
load_skills() {
  local list="${SCRIPT_DIR}/skills.list"
  local line trimmed
  SKILLS=()
  [[ -f "$list" ]] || die "skills list not found: ${list}"
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="${line%%#*}"
    trimmed="$(trim_ws "$line")"
    [[ -z "$trimmed" ]] && continue
    case "$trimmed" in
      *[!a-z0-9-]*|-*)
        die "invalid skill name in ${list}: ${trimmed}"
        ;;
    esac
    SKILLS+=("$trimmed")
  done < "$list"
  if [[ ${#SKILLS[@]} -eq 0 ]]; then
    die "skills list is empty: ${list}"
  fi
}

MODE="sync"
if [[ "${1:-}" == "--check" ]]; then
  MODE="check"
elif [[ $# -gt 0 ]]; then
  die "unknown argument: $1 (expected --check or nothing)"
fi

load_skills

for f in "${LIB_FILES[@]}"; do
  [[ -f "${CANONICAL_DIR}/${f}" ]] || die "canonical source missing: ${CANONICAL_DIR}/${f}"
done

STATUS=0
for skill in ${SKILLS[@]+"${SKILLS[@]}"}; do
  # role-basic is the canonical source. Never vendor a copy back into it.
  if [[ "$skill" == "role-basic" ]]; then
    continue
  fi
  lib_dir="${SKILLS_ROOT}/${skill}/scripts/_lib"
  for f in "${LIB_FILES[@]}"; do
    src="${CANONICAL_DIR}/${f}"
    dst="${lib_dir}/${f}"
    if [[ "$MODE" == "check" ]]; then
      if [[ ! -f "$dst" ]]; then
        printf 'sync-lib: MISSING %s/scripts/_lib/%s\n' "$skill" "$f" >&2
        STATUS=1
      elif ! cmp -s "$src" "$dst"; then
        printf 'sync-lib: OUT OF SYNC %s/scripts/_lib/%s\n' "$skill" "$f" >&2
        STATUS=1
      fi
    else
      mkdir -p "$lib_dir"
      cp "$src" "$dst"
      chmod 0755 "$dst"
      printf 'sync-lib: synced %s/scripts/_lib/%s\n' "$skill" "$f"
    fi
  done
done

if [[ "$MODE" == "check" ]]; then
  if [[ $STATUS -eq 0 ]]; then
    printf 'sync-lib: all vendored copies are in sync\n'
  else
    printf 'sync-lib: run tools/sync-lib.sh to fix\n' >&2
  fi
fi
exit "$STATUS"
