#!/usr/bin/env bash
# version: 0.28.13
# Resolve a stored file and optionally download its bytes (GET /api/fs/:file_id).
# File: fs-file-get.sh
#
# Changes in v0.28.13:
# - Initial script. Prints the FILE-SUC-004 JSON. With --output, downloads data.url
#   (falling back to data.download_url) using TLS, RESOLVE, and timeouts.

set -euo pipefail

die() {
  echo "fs-file-get: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: fs-file-get.sh <file_id> [--output <file_path>]

Without --output, prints the JSON from GET /api/fs/<file_id>.
With --output, downloads the presigned URL to <file_path> and prints that same JSON.
The live success payload is FILE-SUC-004: data.url, data.ttl_seconds, and data.metadata.
EOF
  exit 1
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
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

[[ $# -ge 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
FILE_ID="$(printf '%s' "$1" | xargs)"
shift
is_uuid "$FILE_ID" || die "file id must be a UUID"

OUTPUT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --output)
      shift
      [[ $# -gt 0 ]] || die "missing value after --output"
      OUTPUT="$1"
      ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
command -v curl >/dev/null 2>&1 || die "required command not found: curl"

resolve_auth
set +e
RESP="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/fs/${FILE_ID}")"
req_rc=$?
set -e
if [[ "$req_rc" -ne 0 ]]; then
  printf '%s\n' "$RESP"
  exit "$req_rc"
fi

if [[ -z "$OUTPUT" ]]; then
  printf '%s\n' "$RESP"
  exit 0
fi

SUCCESS="$(printf '%s' "$RESP" | jq -r '.success // false' 2>/dev/null || echo false)"
[[ "$SUCCESS" == "true" ]] || die "file resolve did not succeed"
DOWNLOAD_URL="$(printf '%s' "$RESP" | jq -r '.data.url // .data.download_url // empty')"
[[ -n "$DOWNLOAD_URL" ]] || die "response has no data.url"

load_env_file
CURL_TLS_ARGS=()
CA_CERT_FILE="${CA_CERT_FILE:-}"
if [[ -n "$CA_CERT_FILE" ]]; then
  [[ -r "$CA_CERT_FILE" ]] || die "CA_CERT_FILE is not readable: $CA_CERT_FILE"
  CURL_TLS_ARGS+=(--cacert "$CA_CERT_FILE")
elif is_truthy "${TLS_INSECURE:-0}"; then
  CURL_TLS_ARGS+=(-k)
fi
build_resolve_args

OUT_DIR="$(dirname "$OUTPUT")"
mkdir -p "$OUT_DIR"
TMP_OUT="$(mktemp "${OUT_DIR}/role-file.XXXXXX")"
cleanup() {
  if [[ -n "${TMP_OUT:-}" && -f "$TMP_OUT" ]]; then
    rm -f "$TMP_OUT"
  fi
}
trap cleanup EXIT

attempt=0
while true; do
  set +e
  HTTP_CODE="$(curl -sS -o "$TMP_OUT" -w '%{http_code}' \
    --connect-timeout "${CONNECT_TIMEOUT:-10}" \
    --max-time "${MAX_TIME:-300}" \
    ${CURL_TLS_ARGS[@]+"${CURL_TLS_ARGS[@]}"} \
    ${RESOLVE_ARGS[@]+"${RESOLVE_ARGS[@]}"} \
    "$DOWNLOAD_URL")"
  rc=$?
  set -e
  if [[ $rc -eq 0 && "$HTTP_CODE" =~ ^2[0-9][0-9]$ ]]; then
    break
  fi
  case "$rc" in
    7|28|35|52|56)
      max_retries="${NET_RETRY_COUNT:-3}"
      [[ "$max_retries" =~ ^[0-9]+$ ]] || max_retries=3
      if [[ "$attempt" -ge "$max_retries" ]]; then
        die "download failed (curl exit ${rc}) after ${max_retries} retries"
      fi
      case "$attempt" in
        0) delay=1 ;;
        1) delay=2 ;;
        *) delay=4 ;;
      esac
      attempt=$((attempt + 1))
      echo "fs-file-get: transient network error (curl ${rc}), retry ${attempt}/${max_retries} in ${delay}s" >&2
      sleep "$delay"
      continue
      ;;
  esac
  die "download failed (curl exit ${rc}, HTTP ${HTTP_CODE})"
done

mv "$TMP_OUT" "$OUTPUT"
TMP_OUT=""
trap - EXIT
printf '%s\n' "$RESP"
