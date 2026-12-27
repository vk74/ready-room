#!/usr/bin/env bash
# version: 0.29.19
# Revoke one approved process-contract clause
# (POST /api/core/process-contracts/clauses/:clauseId/revoke, PRC-SUC-005).
# File: process-contracts-clause-revoke.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm. Optional --note. Body is camelCase note.

set -euo pipefail

die() {
  echo "process-contracts-clause-revoke: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: process-contracts-clause-revoke.sh <clause_uuid> [--note "<text>"] --confirm
       process-contracts-clause-revoke.sh --help

POST /api/core/process-contracts/clauses/:clauseId/revoke
Content-Type: application/json
Body: {"note":"<text>"} when --note is set, otherwise {}.
Success: 200 PRC-SUC-005
data is the updated clause.

--confirm is required. Without it this script does not call the API.
The clause must be approved. Revoking it marks the contract revoked.
An active version is paused. Open Work approvals for that version are cancelled.
--note is optional. The server does not require a minimum length on revoke.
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi

CLAUSE_ID=""
NOTE=""
NOTE_SET=0
CONFIRM=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --note)
      shift
      [[ $# -gt 0 ]] || die "missing value after --note"
      NOTE="$(trim_text "$1")"
      NOTE_SET=1
      ;;
    --confirm)
      [[ "$CONFIRM" -eq 0 ]] || die "--confirm was given twice"
      CONFIRM=1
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
if [[ "$CONFIRM" -eq 0 ]]; then
  die "refusing to revoke without --confirm. Re-run with --confirm after reading the clause"
fi

printf '%s\n' "process-contracts-clause-revoke: revoking clause ${CLAUSE_ID}" >&2

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
if [[ "$NOTE_SET" -eq 1 ]]; then
  BODY="$(jq -n --arg note "$NOTE" '{note: $note}')"
else
  BODY='{}'
fi

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/core/process-contracts/clauses/${CLAUSE_ID}/revoke" \
  -H "Content-Type: application/json" \
  --data-stdin
