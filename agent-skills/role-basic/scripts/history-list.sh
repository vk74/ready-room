#!/usr/bin/env bash
# version: 0.28.18
# List change-history events for one Work item or one Knowledge Base node.
# File: history-list.sh
#
# Changes in v0.28.18:
# - Initial script. --entity-type selects GET /api/work/history (WORK-SUC-006)
#   or GET /api/kb/history. Work and KB flags are rejected on the other family.

set -euo pipefail

die() {
  echo "history-list: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: history-list.sh --entity-type <type> --entity-id <uuid>
       [--tree-id <uuid>] [--include-children] [--category <cat>]
       [--actor-id <uuid>] [--limit N] [--before-at ISO --before-id UUID]

Work types: service_request, manual_task, approval, acceptance.
  GET /api/work/history (WORK-SUC-006).
  --include-children is valid only for service_request.
  --category is all, lifecycle, assignment, decision, attributes, attachments, or children.
  --limit is an integer 1..100 (server default 30 when omitted).
  --before-at and --before-id must be passed together.
  --tree-id is rejected.

Knowledge Base types: kb_tree, kb_folder, kb_article.
  GET /api/kb/history.
  kb_tree sends tree_id=<entity-id> and rejects --tree-id.
  kb_folder requires --tree-id and sends tree_id plus folder_id=<entity-id>.
  kb_article sends article_id=<entity-id> and rejects --tree-id.
  --include-children, --category, and --actor-id are rejected.
  --limit is a positive integer (server default 30, max 100).
EOF
  exit 1
}

trim() {
  printf '%s' "$1" | xargs
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_work_type() {
  case "$1" in
    service_request|manual_task|approval|acceptance) return 0 ;;
    *) return 1 ;;
  esac
}

is_kb_type() {
  case "$1" in
    kb_tree|kb_folder|kb_article) return 0 ;;
    *) return 1 ;;
  esac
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

require_cursor_pair() {
  if [[ -n "$BEFORE_AT" || -n "$BEFORE_ID" ]]; then
    [[ -n "$BEFORE_AT" && -n "$BEFORE_ID" ]] || die "keyset pagination requires both --before-at and --before-id"
    is_uuid "$BEFORE_ID" || die "not a UUID: $BEFORE_ID"
  fi
}

ENTITY_TYPE=""
ENTITY_ID=""
TREE_ID=""
INCLUDE_CHILDREN=0
CATEGORY=""
ACTOR_ID=""
LIMIT=""
BEFORE_AT=""
BEFORE_ID=""

[[ $# -gt 0 ]] || usage

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      ;;
    --entity-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-type"
      ENTITY_TYPE="$(lower "$(trim "$1")")"
      ;;
    --entity-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-id"
      ENTITY_ID="$(trim "$1")"
      ;;
    --tree-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --tree-id"
      TREE_ID="$(trim "$1")"
      ;;
    --include-children)
      INCLUDE_CHILDREN=1
      ;;
    --category)
      shift
      [[ $# -gt 0 ]] || die "missing value after --category"
      CATEGORY="$(lower "$(trim "$1")")"
      ;;
    --actor-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --actor-id"
      ACTOR_ID="$(trim "$1")"
      ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim "$1")"
      ;;
    --before-at)
      shift
      [[ $# -gt 0 ]] || die "missing value after --before-at"
      BEFORE_AT="$(trim "$1")"
      ;;
    --before-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --before-id"
      BEFORE_ID="$(trim "$1")"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$ENTITY_TYPE" ]] || die "--entity-type is required"

if is_work_type "$ENTITY_TYPE"; then
  [[ -z "$TREE_ID" ]] || die "--tree-id is not valid for Work history"
  if [[ "$INCLUDE_CHILDREN" -eq 1 && "$ENTITY_TYPE" != "service_request" ]]; then
    die "--include-children is only valid for entity type service_request"
  fi
  case "$CATEGORY" in
    ""|all|lifecycle|assignment|decision|attributes|attachments|children) ;;
    *) die "category must be all, lifecycle, assignment, decision, attributes, attachments, or children" ;;
  esac
  if [[ -n "$ACTOR_ID" ]]; then
    is_uuid "$ACTOR_ID" || die "not a UUID: $ACTOR_ID"
  fi
  if [[ -n "$LIMIT" ]]; then
    [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..100"
    [[ "$LIMIT" -le 100 ]] || die "limit must be an integer 1..100"
  fi
elif is_kb_type "$ENTITY_TYPE"; then
  [[ "$INCLUDE_CHILDREN" -eq 0 ]] || die "--include-children is not valid for Knowledge Base history (kb_tree, kb_folder, kb_article)"
  [[ -z "$CATEGORY" ]] || die "--category is not valid for Knowledge Base history"
  [[ -z "$ACTOR_ID" ]] || die "--actor-id is not valid for Knowledge Base history"
  case "$ENTITY_TYPE" in
    kb_tree)
      [[ -z "$TREE_ID" ]] || die "--tree-id is not valid for kb_tree; pass the tree UUID as --entity-id"
      ;;
    kb_article)
      [[ -z "$TREE_ID" ]] || die "--tree-id is not valid for kb_article"
      ;;
    kb_folder)
      [[ -n "$TREE_ID" ]] || die "kb_folder requires --tree-id <uuid>"
      is_uuid "$TREE_ID" || die "not a UUID: $TREE_ID"
      ;;
  esac
  if [[ -n "$LIMIT" ]]; then
    [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be a positive integer"
  fi
else
  die "entity type must be service_request, manual_task, approval, acceptance, kb_tree, kb_folder, or kb_article"
fi

[[ -n "$ENTITY_ID" ]] || die "--entity-id is required"
is_uuid "$ENTITY_ID" || die "not a UUID: $ENTITY_ID"
require_cursor_pair

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

if is_work_type "$ENTITY_TYPE"; then
  QUERY="$(jq -nr \
    --arg entity_type "$ENTITY_TYPE" \
    --arg entity_id "$ENTITY_ID" \
    --arg include_children "$INCLUDE_CHILDREN" \
    --arg category "$CATEGORY" \
    --arg actor_id "$ACTOR_ID" \
    --arg limit "$LIMIT" \
    --arg before_at "$BEFORE_AT" \
    --arg before_id "$BEFORE_ID" \
    '
    [
      "entity_type=\($entity_type|@uri)",
      "entity_id=\($entity_id|@uri)",
      (if $include_children == "1" then "include_children=true" else empty end),
      (if $category != "" then "category=\($category|@uri)" else empty end),
      (if $actor_id != "" then "actor_id=\($actor_id|@uri)" else empty end),
      (if $limit != "" then "limit=\($limit|@uri)" else empty end),
      (if $before_at != "" then "before_at=\($before_at|@uri)" else empty end),
      (if $before_id != "" then "before_id=\($before_id|@uri)" else empty end)
    ] | join("&")
    ')"
  REQUEST_PATH="/api/work/history?${QUERY}"
else
  TREE_QUERY=""
  FOLDER_QUERY=""
  ARTICLE_QUERY=""
  case "$ENTITY_TYPE" in
    kb_tree) TREE_QUERY="$ENTITY_ID" ;;
    kb_folder)
      TREE_QUERY="$TREE_ID"
      FOLDER_QUERY="$ENTITY_ID"
      ;;
    kb_article) ARTICLE_QUERY="$ENTITY_ID" ;;
  esac
  QUERY="$(jq -nr \
    --arg tree_id "$TREE_QUERY" \
    --arg folder_id "$FOLDER_QUERY" \
    --arg article_id "$ARTICLE_QUERY" \
    --arg limit "$LIMIT" \
    --arg before_at "$BEFORE_AT" \
    --arg before_id "$BEFORE_ID" \
    '
    [
      (if $tree_id != "" then "tree_id=\($tree_id|@uri)" else empty end),
      (if $folder_id != "" then "folder_id=\($folder_id|@uri)" else empty end),
      (if $article_id != "" then "article_id=\($article_id|@uri)" else empty end),
      (if $limit != "" then "limit=\($limit|@uri)" else empty end),
      (if $before_at != "" then "before_at=\($before_at|@uri)" else empty end),
      (if $before_id != "" then "before_id=\($before_id|@uri)" else empty end)
    ] | join("&")
    ')"
  REQUEST_PATH="/api/kb/history?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
