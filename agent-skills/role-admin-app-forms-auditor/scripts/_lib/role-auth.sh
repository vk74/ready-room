#!/usr/bin/env bash
# version: 0.28.13
# Exchange API_KEY for a short-lived Bearer JWT and cache it per bot and host.
# File: role-auth.sh
#
# Changes in v0.28.13:
# - Default cache file is role-auth-<key_id>-<host_slug>.json (mode 600) unless TOKEN_CACHE_FILE is set.
# - curl uses connect/max timeouts, one --resolve per RESOLVE entry, and retries curl exits 7, 28, 35, 52, 56.
# - HTTP 429 / RTE-ERR-429 sleeps for meta.retryAfter (default 5) and retries up to twice when that wait is within MAX_RETRY_AFTER.
#
# The cache path algorithm matches role-request.sh. Keep the two copies identical.
#
# Exit codes: 0 success, 1 missing/invalid env, 2 auth failed, 3 parse/dependency error

set -euo pipefail

CACHE_DIR="${AGENT_HOME:-$HOME/.agent-skills}/cache"
CACHE_FILE=""
ENV_FILE="${ENV_FILE:-${AGENT_HOME:-$HOME/.agent-skills}/role.env}"

# Agent tool calls often run in fresh shells. Real environment variables win
# over role.env. RESOLVE, TLS_INSECURE, and CA_CERT_FILE are loaded from the
# file when they are unset, even if BASE_URL and API_KEY are already exported.
load_env_file() {
  [[ -r "$ENV_FILE" ]] || return 0
  local prev_base="${BASE_URL:-}" prev_key="${API_KEY:-}"
  local prev_tls="${TLS_INSECURE:-}" prev_ca="${CA_CERT_FILE:-}"
  local prev_resolve="${RESOLVE:-}"
  local resolve_set=0 tls_set=0 ca_set=0
  [[ "${RESOLVE+x}" == "x" ]] && resolve_set=1
  [[ "${TLS_INSECURE+x}" == "x" ]] && tls_set=1
  [[ "${CA_CERT_FILE+x}" == "x" ]] && ca_set=1
  if [[ -n "$prev_base" && -n "$prev_key" && "$resolve_set" -eq 1 && "$tls_set" -eq 1 && "$ca_set" -eq 1 ]]; then
    return 0
  fi
  # shellcheck disable=SC1090
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
  if [[ -n "$prev_base" ]]; then BASE_URL="$prev_base"; fi
  if [[ -n "$prev_key" ]]; then API_KEY="$prev_key"; fi
  if [[ "$tls_set" -eq 1 ]]; then TLS_INSECURE="$prev_tls"; fi
  if [[ "$ca_set" -eq 1 ]]; then CA_CERT_FILE="$prev_ca"; fi
  if [[ "$resolve_set" -eq 1 ]]; then RESOLVE="$prev_resolve"; fi
}
load_env_file

die() {
  echo "role-auth: $*" >&2
  exit "${2:-1}"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1" 3
}

is_truthy() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    1|true|yes|on) return 0 ;;
    *) return 1 ;;
  esac
}

normalize_base_url() {
  local url="${1%/}"
  printf '%s' "$url"
}

validate_api_key_format() {
  local key="$1"
  [[ "$key" == bkey_* ]] || return 1
  local rest="${key#bkey_}"
  local key_id="${rest%%_*}"
  local secret="${rest#*_}"
  [[ -n "$key_id" && -n "$secret" && "$key_id" != "$secret" ]] || return 1
  return 0
}

# Per-bot cache file. TOKEN_CACHE_FILE, when non-empty, is an explicit override.
assign_cache_file() {
  if [[ -n "${TOKEN_CACHE_FILE:-}" ]]; then
    CACHE_FILE="$TOKEN_CACHE_FILE"
    return 0
  fi
  local rest key_id host_slug
  rest="${API_KEY#bkey_}"
  key_id="${rest%%_*}"
  key_id="$(printf '%s' "$key_id" | tr -c 'A-Za-z0-9._-' '_')"
  [[ -n "$key_id" ]] || return 1
  host_slug="$(printf '%s' "$BASE_URL" | tr -c 'A-Za-z0-9._-' '_')"
  [[ -n "$host_slug" ]] || return 1
  CACHE_FILE="${CACHE_DIR}/role-auth-${key_id}-${host_slug}.json"
}

build_resolve_args() {
  RESOLVE_ARGS=()
  local raw="${RESOLVE:-}"
  [[ -n "$raw" ]] || return 0
  local normalized entry
  normalized="$(printf '%s' "$raw" | tr ',' ' ')"
  # shellcheck disable=SC2086
  for entry in $normalized; do
    [[ -n "$entry" ]] || continue
    RESOLVE_ARGS+=(--resolve "$entry")
  done
}

read_retry_after() {
  local raw
  raw="$(printf '%s' "$1" | jq -r '.meta.retryAfter // empty' 2>/dev/null || true)"
  if [[ "$raw" =~ ^[0-9]+$ ]] && [[ "$raw" -gt 0 ]]; then
    printf '%s' "$raw"
    return 0
  fi
  printf '%s' "5"
}

require_cmd curl
require_cmd jq

[[ -n "${BASE_URL:-}" ]] || die "BASE_URL is not set (export it or run role-setup.sh to persist it in ${ENV_FILE})" 1
[[ -n "${API_KEY:-}" ]] || die "API_KEY is not set (export it or run role-setup.sh to persist it in ${ENV_FILE})" 1

BASE_URL="$(normalize_base_url "$BASE_URL")"
API_KEY="$(printf '%s' "$API_KEY" | tr -d '[:space:]')"
TLS_INSECURE_RAW="${TLS_INSECURE:-0}"
CA_CERT_FILE="${CA_CERT_FILE:-}"

validate_api_key_format "$API_KEY" || die "API_KEY must match bkey_<key_id>_<secret>" 1
assign_cache_file || die "could not derive the token cache path" 1

CURL_TLS_ARGS=()
if [[ -n "$CA_CERT_FILE" ]]; then
  [[ -r "$CA_CERT_FILE" ]] || die "CA_CERT_FILE is not readable: $CA_CERT_FILE" 1
  CURL_TLS_ARGS+=(--cacert "$CA_CERT_FILE")
elif is_truthy "$TLS_INSECURE_RAW"; then
  CURL_TLS_ARGS+=(-k)
fi
build_resolve_args

REQUEST_BODY="$(jq -n --arg k "$API_KEY" '{api_key: $k}')"

exchange_once() {
  local attempt=0 rc=0 delay=0
  local max_retries="${NET_RETRY_COUNT:-3}"
  [[ "$max_retries" =~ ^[0-9]+$ ]] || max_retries=3
  while true; do
    set +e
    HTTP_RESPONSE="$(printf '%s' "$REQUEST_BODY" | curl -sS \
      --connect-timeout "${CONNECT_TIMEOUT:-10}" \
      --max-time "${MAX_TIME:-60}" \
      -w $'\n%{http_code}' -X POST \
      "${BASE_URL}/api/auth/bot/token" \
      -H "Content-Type: application/json" \
      ${CURL_TLS_ARGS[@]+"${CURL_TLS_ARGS[@]}"} \
      ${RESOLVE_ARGS[@]+"${RESOLVE_ARGS[@]}"} \
      --data-binary @-)"
    rc=$?
    set -e
    if [[ $rc -eq 0 ]]; then
      return 0
    fi
    case "$rc" in
      7|28|35|52|56) ;;
      *) die "network error calling /api/auth/bot/token (curl exit ${rc})" 2 ;;
    esac
    if [[ "$attempt" -ge "$max_retries" ]]; then
      die "network error calling /api/auth/bot/token (curl exit ${rc}) after ${max_retries} retries" 2
    fi
    case "$attempt" in
      0) delay=1 ;;
      1) delay=2 ;;
      *) delay=4 ;;
    esac
    attempt=$((attempt + 1))
    echo "role-auth: transient network error (curl ${rc}), retry ${attempt}/${max_retries} in ${delay}s" >&2
    sleep "$delay"
  done
}

rate_tries=0
while true; do
  exchange_once
  HTTP_BODY="$(printf '%s' "$HTTP_RESPONSE" | sed '$d')"
  HTTP_CODE="$(printf '%s' "$HTTP_RESPONSE" | tail -n 1)"
  RESP_CODE="$(printf '%s' "$HTTP_BODY" | jq -r '.code // empty' 2>/dev/null || true)"
  if [[ "$HTTP_CODE" == "429" || "$RESP_CODE" == "RTE-ERR-429" ]]; then
    retry_after="$(read_retry_after "$HTTP_BODY")"
    max_after="${MAX_RETRY_AFTER:-120}"
    [[ "$max_after" =~ ^[0-9]+$ ]] || max_after=120
    if [[ "$retry_after" -le "$max_after" && "$rate_tries" -lt 2 ]]; then
      rate_tries=$((rate_tries + 1))
      echo "role-auth: rate limited (RTE-ERR-429), sleeping ${retry_after}s before retry ${rate_tries}/2" >&2
      sleep "$retry_after"
      continue
    fi
  fi
  break
done

SUCCESS="$(printf '%s' "$HTTP_BODY" | jq -r '.success // false')"
RESP_CODE="$(printf '%s' "$HTTP_BODY" | jq -r '.code // empty')"

if [[ "$SUCCESS" != "true" || "$RESP_CODE" != "BOT_AUTH-SUC-001" ]]; then
  echo "role-auth: authentication failed (HTTP ${HTTP_CODE}, code=${RESP_CODE:-unknown})" >&2
  if [[ "$HTTP_CODE" == "404" ]]; then
    echo "role-auth: /api/auth/bot/token is missing. Check that the backend and /api proxy are running." >&2
  fi
  printf '%s\n' "$HTTP_BODY" | jq . >&2 2>/dev/null || printf '%s\n' "$HTTP_BODY" >&2
  exit 2
fi

ACCESS_TOKEN="$(printf '%s' "$HTTP_BODY" | jq -r '.data.accessToken // empty')"
ACCESS_EXPIRES="$(printf '%s' "$HTTP_BODY" | jq -r '.data.accessTokenExpires // empty')"
TOKEN_TYPE="$(printf '%s' "$HTTP_BODY" | jq -r '.data.tokenType // "Bearer"')"

[[ -n "$ACCESS_TOKEN" && -n "$ACCESS_EXPIRES" ]] || die "unexpected response shape from /api/auth/bot/token" 3

mkdir -p "$CACHE_DIR"
OBTAINED_AT="$(date +%s)"

(
  umask 077
  jq -n \
    --arg baseUrl "$BASE_URL" \
    --arg accessToken "$ACCESS_TOKEN" \
    --arg tokenType "$TOKEN_TYPE" \
    --argjson accessTokenExpires "$ACCESS_EXPIRES" \
    --argjson obtainedAt "$OBTAINED_AT" \
    '{
      baseUrl: $baseUrl,
      accessToken: $accessToken,
      tokenType: $tokenType,
      accessTokenExpires: $accessTokenExpires,
      obtainedAt: $obtainedAt
    }' >"$CACHE_FILE"
)
chmod 600 "$CACHE_FILE"

export ACCESS_TOKEN="$ACCESS_TOKEN"

echo "role-auth: success (expires at ${ACCESS_EXPIRES}, cached to ${CACHE_FILE})"
printf '%s\n' "$HTTP_BODY" | jq '{success, code, data: {accessTokenExpires: .data.accessTokenExpires, tokenType: .data.tokenType}}'
