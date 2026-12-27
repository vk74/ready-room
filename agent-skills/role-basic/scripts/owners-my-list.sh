#!/usr/bin/env bash
# version: 0.29.19
# List entities owned by the caller (GET /api/core/owners/my, OWN-SUC-001).
# File: owners-my-list.sh
#
# Changes in v0.29.19:
# - Initial script. No arguments. Success data.items is the owned-entity list.

set -euo pipefail

die() {
  echo "owners-my-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: owners-my-list.sh
       owners-my-list.sh --help

GET /api/core/owners/my
Success: 200 OWN-SUC-001
data.items lists every entity this active account or bot owns.
Each row has entity_type, entity_id, title, code, is_system,
inherited_from_line, can_self_transfer, and optional inherited_parent_id
and inherited_parent_title.

entity_type is one of: organization, product, product_line,
reference_dictionary, catalog_section, price_list, service, work_item_form,
process, group, kb_tree, comm_channel, bot.
price_list entity_id is a decimal id. Every other type uses a UUID.
A bot row has can_self_transfer false. POST /api/core/owners/transfer rejects entityType bot with OWN-ERR-400-TRANSFER-BOT.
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 0 ]] || { usage >&2; exit 1; }

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/owners/my
