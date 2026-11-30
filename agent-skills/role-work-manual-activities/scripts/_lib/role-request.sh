#!/usr/bin/env bash
# version: 0.28.13
# Authenticated curl with a per-bot JWT cache, header-file auth, and retries.
# File: role-request.sh
#
# Changes in v0.28.13:
# - Authorization is written to a mode-600 temp file and passed as -H @file so the Bearer token is not a process argument.
# - --data-stdin and --data-binary @- are buffered to a mode-600 file so 401, 429, and network retries resend the body.
# - curl uses connect/max timeouts, one --resolve per RESOLVE entry, and retries curl exits 7, 28, 35, 52, 56.
# - HTTP 429 / RTE-ERR-429 sleeps for meta.retryAfter (default 5) and retries up to twice when that wait is within MAX_RETRY_AFTER.
# - Default cache file matches role-auth.sh: role-auth-<key_id>-<host_slug>.json unless TOKEN_CACHE_FILE is set.
# - EXIT cleanup returns success so a 2xx response is not reported as a failure when no body file was used.
#
# Usage: role-request.sh <METHOD> <path> [curl extra args...]
#        Pass --data-stdin to read the request body from stdin (kept off the curl argv).
# Example: role-request.sh GET /api/auth/permissions

set -euo pipefail

EXPIRY_BUFFER_SEC=60
CACHE_DIR="${AGENT_HOME:-$HOME/.agent-skills}/cache"
CACHE_FILE=""
ENV_FILE="${ENV_FILE:-${AGENT_HOME:-$HOME/.agent-skills}/role.env}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HDR_FILE=""
BODY_FILE=""

cleanup() {
  if [[ -n "$HDR_FILE" && -f "$HDR_FILE" ]]; then
    rm -f "$HDR_FILE"
  fi
  if [[ -n "$BODY_FILE" && -f "$BODY_FILE" ]]; then
    rm -f "$BODY_FILE"
  fi
}
trap cleanup EXIT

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
  echo "role-request: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

is_truthy() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    1|true|yes|on) return 0 ;;
    *) return 1 ;;
  esac
}

assign_cache_file() {
  if [[ -n "${TOKEN_CACHE_FILE:-}" ]]; then
    CACHE_FILE="$TOKEN_CACHE_FILE"
    return 0
  fi
  [[ -n "${API_KEY:-}" && -n "${BASE_URL:-}" ]] || return 1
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

token_is_valid() {
  local expires now
  [[ -n "$CACHE_FILE" && -f "$CACHE_FILE" ]] || return 1
  expires="$(jq -r '.accessTokenExpires // 0' "$CACHE_FILE" 2>/dev/null || echo 0)"
  now="$(date +%s)"
  [[ "$expires" =~ ^[0-9]+$ ]] || return 1
  (( now + EXPIRY_BUFFER_SEC < expires ))
}

load_token() {
  [[ -n "$CACHE_FILE" && -f "$CACHE_FILE" ]] || return 1
  jq -r '.accessToken // empty' "$CACHE_FILE"
}

load_base_url() {
  if [[ -n "$CACHE_FILE" && -f "$CACHE_FILE" ]]; then
    local cached
    cached="$(jq -r '.baseUrl // empty' "$CACHE_FILE")"
    if [[ -n "$cached" ]]; then
      printf '%s' "${cached%/}"
      return 0
    fi
  fi
  if [[ -n "${BASE_URL:-}" ]]; then
    printf '%s' "${BASE_URL%/}"
    return 0
  fi
  return 1
}

ensure_auth() {
  if token_is_valid; then
    return 0
  fi
  echo "role-request: token missing or expired, re-authenticating..." >&2
  bash "${SCRIPT_DIR}/role-auth.sh" >/dev/null
}

response_is_auth_error() {
  local body="$1"
  local success code
  success="$(printf '%s' "$body" | jq -r '.success // empty' 2>/dev/null || true)"
  code="$(printf '%s' "$body" | jq -r '.code // empty' 2>/dev/null || true)"
  [[ "$success" == "false" && ( "$code" == "AUT-ERR-401" || "$code" == "BOT_AUTH-ERR-401" ) ]]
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

is_json_body_method() {
  case "$METHOD" in
    POST|PUT|PATCH) return 0 ;;
    *) return 1 ;;
  esac
}

has_content_type_header() {
  local prev_is_header=0 arg header_value normalized
  for arg in "${REQUEST_ARGS[@]+"${REQUEST_ARGS[@]}"}"; do
    if [[ "$prev_is_header" -eq 1 ]]; then
      normalized="$(printf '%s' "$arg" | tr '[:upper:]' '[:lower:]')"
      [[ "$normalized" == content-type:* ]] && return 0
      prev_is_header=0
      continue
    fi
    case "$arg" in
      -H|--header)
        prev_is_header=1
        ;;
      -H*)
        header_value="${arg#-H}"
        if [[ -n "$header_value" ]]; then
          normalized="$(printf '%s' "$header_value" | tr '[:upper:]' '[:lower:]')"
          [[ "$normalized" == content-type:* ]] && return 0
        fi
        ;;
      --header=*)
        header_value="${arg#--header=}"
        normalized="$(printf '%s' "$header_value" | tr '[:upper:]' '[:lower:]')"
        [[ "$normalized" == content-type:* ]] && return 0
        ;;
    esac
  done
  return 1
}

# Buffer stdin when the caller asked for --data-stdin or a curl @- body.
# Retries cannot reread the original pipe, so the bytes live in BODY_FILE.
buffer_stdin_body() {
  local arg prev="" need=0
  for arg in "${REQUEST_ARGS[@]+"${REQUEST_ARGS[@]}"}"; do
    if [[ "$arg" == "--data-stdin" ]]; then
      need=1
    fi
    if [[ ( "$prev" == "--data" || "$prev" == "--data-binary" || "$prev" == "-d" ) && "$arg" == "@-" ]]; then
      need=1
    fi
    case "$arg" in
      --data=@-|--data-binary=@-|-d@-) need=1 ;;
    esac
    prev="$arg"
  done
  [[ "$need" -eq 1 ]] || return 0
  BODY_FILE="$(mktemp "${TMPDIR:-/tmp}/role-body.XXXXXX")"
  chmod 600 "$BODY_FILE"
  cat >"$BODY_FILE"
  local -a rewritten=()
  prev=""
  for arg in "${REQUEST_ARGS[@]+"${REQUEST_ARGS[@]}"}"; do
    if [[ "$arg" == "--data-stdin" ]]; then
      rewritten+=(--data-binary "@${BODY_FILE}")
      prev=""
      continue
    fi
    if [[ ( "$prev" == "--data" || "$prev" == "--data-binary" || "$prev" == "-d" ) && "$arg" == "@-" ]]; then
      rewritten+=("@${BODY_FILE}")
      prev=""
      continue
    fi
    case "$arg" in
      --data=@-|--data-binary=@-|-d@-)
        rewritten+=(--data-binary "@${BODY_FILE}")
        prev=""
        continue
        ;;
    esac
    rewritten+=("$arg")
    prev="$arg"
  done
  REQUEST_ARGS=("${rewritten[@]+"${rewritten[@]}"}")
}

write_auth_header() {
  printf 'Authorization: Bearer %s\n' "$TOKEN" >"$HDR_FILE"
}

require_cmd curl
require_cmd jq

[[ $# -ge 2 ]] || die "usage: role-request.sh <METHOD> <path> [curl args...]"

METHOD="$(printf '%s' "$1" | tr '[:lower:]' '[:upper:]')"
PATH_PART="$2"
shift 2
REQUEST_ARGS=("$@")

[[ "$PATH_PART" == /* ]] || die "path must start with / (e.g. /api/auth/permissions)"

HDR_FILE="$(mktemp "${TMPDIR:-/tmp}/role-hdr.XXXXXX")"
chmod 600 "$HDR_FILE"

if [[ -n "${BASE_URL:-}" ]]; then
  BASE_URL="${BASE_URL%/}"
fi
if [[ -n "${API_KEY:-}" ]]; then
  API_KEY="$(printf '%s' "$API_KEY" | tr -d '[:space:]')"
fi

TLS_INSECURE_RAW="${TLS_INSECURE:-0}"
CA_CERT_FILE="${CA_CERT_FILE:-}"
CURL_TLS_ARGS=()
if [[ -n "$CA_CERT_FILE" ]]; then
  [[ -r "$CA_CERT_FILE" ]] || die "CA_CERT_FILE is not readable: $CA_CERT_FILE"
  CURL_TLS_ARGS+=(--cacert "$CA_CERT_FILE")
elif is_truthy "$TLS_INSECURE_RAW"; then
  CURL_TLS_ARGS+=(-k)
fi
build_resolve_args
buffer_stdin_body

if is_json_body_method && ! has_content_type_header; then
  REQUEST_ARGS=(-H "Content-Type: application/json" "${REQUEST_ARGS[@]+"${REQUEST_ARGS[@]}"}")
fi

assign_cache_file || die "BASE_URL and API_KEY are required to locate the token cache (run role-setup.sh)"

ensure_auth

BASE_URL="$(load_base_url)" || die "BASE_URL not set and no cache found — run role-setup.sh (persists config) or role-auth.sh first"
TOKEN="$(load_token)" || die "no access token in cache"
URL="${BASE_URL}${PATH_PART}"
write_auth_header

curl_once() {
  local attempt=0 rc=0 delay=0
  local max_retries="${NET_RETRY_COUNT:-3}"
  [[ "$max_retries" =~ ^[0-9]+$ ]] || max_retries=3
  while true; do
    set +e
    HTTP_RESPONSE="$(curl -sS \
      --connect-timeout "${CONNECT_TIMEOUT:-10}" \
      --max-time "${MAX_TIME:-120}" \
      -w $'\n%{http_code}' -X "$METHOD" \
      -H @"$HDR_FILE" \
      -H "Accept: application/json" \
      ${CURL_TLS_ARGS[@]+"${CURL_TLS_ARGS[@]}"} \
      ${RESOLVE_ARGS[@]+"${RESOLVE_ARGS[@]}"} \
      "$URL" \
      "${REQUEST_ARGS[@]+"${REQUEST_ARGS[@]}"}")"
    rc=$?
    set -e
    if [[ $rc -eq 0 ]]; then
      return 0
    fi
    case "$rc" in
      7|28|35|52|56) ;;
      *) die "network error calling ${PATH_PART} (curl exit ${rc})" ;;
    esac
    if [[ "$attempt" -ge "$max_retries" ]]; then
      die "network error calling ${PATH_PART} (curl exit ${rc}) after ${max_retries} retries"
    fi
    case "$attempt" in
      0) delay=1 ;;
      1) delay=2 ;;
      *) delay=4 ;;
    esac
    attempt=$((attempt + 1))
    echo "role-request: transient network error (curl ${rc}), retry ${attempt}/${max_retries} in ${delay}s" >&2
    sleep "$delay"
  done
}

auth_retried=0
rate_tries=0
while true; do
  curl_once
  HTTP_BODY="$(printf '%s' "$HTTP_RESPONSE" | sed '$d')"
  HTTP_CODE="$(printf '%s' "$HTTP_RESPONSE" | tail -n 1)"
  RESP_CODE="$(printf '%s' "$HTTP_BODY" | jq -r '.code // empty' 2>/dev/null || true)"
  if [[ "$auth_retried" -eq 0 ]] && { [[ "$HTTP_CODE" == "401" ]] || response_is_auth_error "$HTTP_BODY"; }; then
    echo "role-request: got 401, retrying after re-auth..." >&2
    bash "${SCRIPT_DIR}/role-auth.sh" >/dev/null
    TOKEN="$(load_token)" || die "re-auth did not produce a token"
    write_auth_header
    auth_retried=1
    continue
  fi
  if [[ "$HTTP_CODE" == "429" || "$RESP_CODE" == "RTE-ERR-429" ]]; then
    retry_after="$(read_retry_after "$HTTP_BODY")"
    max_after="${MAX_RETRY_AFTER:-120}"
    [[ "$max_after" =~ ^[0-9]+$ ]] || max_after=120
    if [[ "$retry_after" -le "$max_after" && "$rate_tries" -lt 2 ]]; then
      rate_tries=$((rate_tries + 1))
      echo "role-request: rate limited (RTE-ERR-429), sleeping ${retry_after}s before retry ${rate_tries}/2" >&2
      sleep "$retry_after"
      continue
    fi
  fi
  break
done

printf '%s\n' "$HTTP_BODY"
echo "role-request: HTTP ${HTTP_CODE}" >&2
[[ "$HTTP_CODE" =~ ^[0-9]+$ ]] || exit 1
[[ "$HTTP_CODE" -ge 200 && "$HTTP_CODE" -lt 300 ]]
