#!/usr/bin/env bash
# version: 0.28.13
# Upload a local file to a presigned storage URL. This call does not send the JWT.
# File: fs-upload-put.sh
#
# Changes in v0.28.13:
# - Honors RESOLVE, TLS_INSECURE, and CA_CERT_FILE from the environment or role.env.
# - Passes --connect-timeout and --max-time. Retries curl exits 7, 28, 35, 52, and 56.
#
# Changes in v1.1.0:
# - Portability: expanding the empty CURL_HEADERS array no longer trips
#   `set -u` on bash 3.2 (macOS default) — uses the ${arr[@]+...} idiom.
#
# Changes in v1.0.0:
# - Initial direct PUT script for presigned upload URLs.
# - Supports optional headers JSON and ignores forbidden Host/Content-Length.

set -euo pipefail

die() {
  echo "fs-upload-put: $*" >&2
  exit 1
}

usage() {
  echo "Usage: fs-upload-put.sh <upload_url> <file_path> [headers.json]" >&2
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

ENV_FILE="${ENV_FILE:-${AGENT_HOME:-$HOME/.agent-skills}/role.env}"

load_env_file() {
  [[ -r "$ENV_FILE" ]] || return 0
  local prev_tls="${TLS_INSECURE:-}" prev_ca="${CA_CERT_FILE:-}"
  local prev_resolve="${RESOLVE:-}"
  local resolve_set=0 tls_set=0 ca_set=0
  [[ "${RESOLVE+x}" == "x" ]] && resolve_set=1
  [[ "${TLS_INSECURE+x}" == "x" ]] && tls_set=1
  [[ "${CA_CERT_FILE+x}" == "x" ]] && ca_set=1
  if [[ "$resolve_set" -eq 1 && "$tls_set" -eq 1 && "$ca_set" -eq 1 ]]; then
    return 0
  fi
  # shellcheck disable=SC1090
  set -a
  # shellcheck disable=SC1090
  . "$ENV_FILE"
  set +a
  if [[ "$tls_set" -eq 1 ]]; then TLS_INSECURE="$prev_tls"; fi
  if [[ "$ca_set" -eq 1 ]]; then CA_CERT_FILE="$prev_ca"; fi
  if [[ "$resolve_set" -eq 1 ]]; then RESOLVE="$prev_resolve"; fi
}
load_env_file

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

[[ $# -ge 2 && $# -le 3 ]] || usage

UPLOAD_URL="$(printf '%s' "$1" | xargs)"
FILE_PATH="$2"
HEADERS_FILE="${3:-}"

[[ -n "$UPLOAD_URL" ]] || usage
[[ -f "$FILE_PATH" ]] || die "file not found: ${FILE_PATH}"

require_cmd curl
require_cmd jq

CURL_HEADERS=()

if [[ -n "$HEADERS_FILE" ]]; then
  [[ -f "$HEADERS_FILE" ]] || die "headers file not found: ${HEADERS_FILE}"
  if ! jq -e 'type=="object"' "$HEADERS_FILE" >/dev/null 2>&1; then
    die "headers file must be a JSON object"
  fi
  while IFS=$'\t' read -r key value; do
    [[ -n "${key:-}" ]] || continue
    lk="$(printf '%s' "$key" | tr '[:upper:]' '[:lower:]')"
    if [[ "$lk" == "host" || "$lk" == "content-length" ]]; then
      continue
    fi
    CURL_HEADERS+=(-H "${key}: ${value}")
  done < <(jq -r 'to_entries[] | [.key, (.value|tostring)] | @tsv' "$HEADERS_FILE")
fi

CURL_TLS_ARGS=()
CA_CERT_FILE="${CA_CERT_FILE:-}"
if [[ -n "$CA_CERT_FILE" ]]; then
  [[ -r "$CA_CERT_FILE" ]] || die "CA_CERT_FILE is not readable: $CA_CERT_FILE"
  CURL_TLS_ARGS+=(--cacert "$CA_CERT_FILE")
elif is_truthy "${TLS_INSECURE:-0}"; then
  CURL_TLS_ARGS+=(-k)
fi
build_resolve_args

attempt=0
while true; do
  set +e
  curl -sS --fail-with-body -X PUT \
    --connect-timeout "${CONNECT_TIMEOUT:-10}" \
    --max-time "${MAX_TIME:-300}" \
    ${CURL_TLS_ARGS[@]+"${CURL_TLS_ARGS[@]}"} \
    ${RESOLVE_ARGS[@]+"${RESOLVE_ARGS[@]}"} \
    ${CURL_HEADERS[@]+"${CURL_HEADERS[@]}"} \
    --upload-file "$FILE_PATH" \
    "$UPLOAD_URL" >/dev/null
  rc=$?
  set -e
  if [[ $rc -eq 0 ]]; then
    break
  fi
  case "$rc" in
    7|28|35|52|56) ;;
    *) die "upload failed (curl exit ${rc})" ;;
  esac
  max_retries="${NET_RETRY_COUNT:-3}"
  [[ "$max_retries" =~ ^[0-9]+$ ]] || max_retries=3
  if [[ "$attempt" -ge "$max_retries" ]]; then
    die "upload failed (curl exit ${rc}) after ${max_retries} retries"
  fi
  case "$attempt" in
    0) delay=1 ;;
    1) delay=2 ;;
    *) delay=4 ;;
  esac
  attempt=$((attempt + 1))
  echo "fs-upload-put: transient network error (curl ${rc}), retry ${attempt}/${max_retries} in ${delay}s" >&2
  sleep "$delay"
done

echo '{"success":true,"code":"FS-PUT-SUC-001"}'
