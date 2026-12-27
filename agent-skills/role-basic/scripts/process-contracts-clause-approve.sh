#!/usr/bin/env bash
# version: 0.29.19
# Approve one pending process-contract clause
# (POST /api/core/process-contracts/clauses/:clauseId/approve, PRC-SUC-003).
# File: process-contracts-clause-approve.sh
#
# Changes in v0.29.19:
# - Initial script. Body is camelCase override and note.
#   --override requires --note of at least 10 Unicode characters.

set -euo pipefail

die() {
  echo "process-contracts-clause-approve: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: process-contracts-clause-approve.sh <clause_uuid> [--override] [--note "<text>"]
       process-contracts-clause-approve.sh --help

POST /api/core/process-contracts/clauses/:clauseId/approve
Content-Type: application/json
Body: {"override":false,"note":""}
Success: 200 PRC-SUC-003
data is the updated clause.

The owner of an entity-scoped clause, or a caller with can_approve on a
scope-all clause, may approve without --override.
--override sends override true. It requires --note of at least 10 Unicode
characters after trim. Use it when can_override is true and can_approve is false.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      if [[ $# -ne 1 ]]; then
        die "--help does not take other arguments"
      fi
      usage
      exit 0
      ;;
  esac
fi

CLAUSE_ID=""
OVERRIDE=0
NOTE=""
NOTE_SET=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --override)
      [[ "$OVERRIDE" -eq 0 ]] || die "--override was given twice"
      OVERRIDE=1
      ;;
    --note)
      shift
      [[ $# -gt 0 ]] || die "missing value after --note"
      NOTE="$(trim_text "$1")"
      NOTE_SET=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$CLAUSE_ID" ]] || die "unexpected argument: $1"
      CLAUSE_ID="$(trim "$1")"
      ;;
  esac
  shift
done

[[ -n "$CLAUSE_ID" ]] || { usage >&2; die "clause_uuid is required"; }
is_uuid "$CLAUSE_ID" || die "clause id must be a UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
if [[ "$OVERRIDE" -eq 1 ]]; then
  [[ "$NOTE_SET" -eq 1 ]] || die "--override requires --note"
  chars="$(printf '%s' "$NOTE" | jq -Rs 'length')"
  [[ "$chars" -ge 10 ]] || die "override note must be at least 10 characters"
fi

if [[ "$OVERRIDE" -eq 1 ]]; then
  OVERRIDE_JSON=true
else
  OVERRIDE_JSON=false
fi
BODY="$(jq -n --argjson override "$OVERRIDE_JSON" --arg note "$NOTE" '{override: $override, note: $note}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/core/process-contracts/clauses/${CLAUSE_ID}/approve" \
  -H "Content-Type: application/json" \
  --data-stdin
