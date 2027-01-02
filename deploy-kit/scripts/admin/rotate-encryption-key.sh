#!/usr/bin/env bash
#
# Version: 0.29.26
# Purpose: Report, rotate, and export the application master encryption key (KEK)
#          and data-encryption keys (DEK) for a deployment directory.
# File: rotate-encryption-key.sh
# Logic:
# - --status prints one JSON object with key ids, fingerprint match, secret presence,
#   previous-KEK presence, and plaintext counts for confidential settings, webhook
#   secrets, and the instance ML-DSA-87 private key seed.
# - --mode kek rotates the master key, restarts be and worker, verifies wrapped DEK
#   fingerprints, then clears APP_ENCRYPTION_KEY_PREVIOUS.
# - --mode dek stages and activates a new data key through /app/api --stage-dek and
#   --rotate-dek, then restarts be and worker.
# - --mode all runs KEK rotation, then DEK rotation, then prints the post-incident checklist.
# - --export-kek requires root or a sudo password on stdin, logs an audit line, and
#   prints JSON with the current KEK.
# - --keygen-escrow, --seal-kek, and --open-kek manage offline HPKE escrow of the KEK.
#
# Changes in v0.29.26:
# - load_runtime_env() returns success when APP_ENCRYPTION_KEY_SECRET_NAME is already set, so --status, --export-kek, and KEK rotation no longer exit 1 under set -e.
#
# Changes in v0.29.25:
# - --status reports expires_at, operations_count, and max_operations of the active data key.
# - --keygen-escrow and --seal-kek run /app/api inside be and print the keypair or envelope JSON.
# - --open-kek recovers the KEK in a throwaway container from the be image, so it also works
#   during restore before be starts. The private key travels over stdin into a tmpfs.
#
# Changes in v0.29.22:
# - --status counts plaintext app.instance.pulse_private_key and reports
#   plaintext_counts.pulse_private_key.
#
# Changes in v0.29.21:
# - Initial encryption-key status, KEK/DEK rotation, and sudo-gated KEK export.
#
# Exit codes:
#   0 - Success
#   1 - Failure

set -euo pipefail

USAGE="usage: rotate-encryption-key.sh <DEPLOYMENT_DIR> --status | --mode kek|dek|all | --export-kek | --keygen-escrow | --seal-kek <escrow-pub-file-or-b64> | --open-kek <escrow-priv-file-or-b64> <envelope-file>"
DEPLOYMENT_DIR="${1:?${USAGE}}"
shift || true

MODE=""
ROTATE_MODE=""
ESCROW_ARG=""
ESCROW_ENVELOPE_FILE=""

# Escrow commands print key material or an envelope, so they run alone.
set_mode() {
  if [[ -n "${MODE}" && ( "${MODE}" == escrow-* || "$1" == escrow-* ) ]]; then
    printf 'ERROR: escrow commands cannot be combined with other commands\n' >&2
    exit 1
  fi
  MODE="$1"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --status)
      set_mode "status"
      shift
      ;;
    --export-kek)
      set_mode "export"
      shift
      ;;
    --keygen-escrow)
      set_mode "escrow-keygen"
      shift
      ;;
    --seal-kek)
      set_mode "escrow-seal"
      if [[ -z "${2:-}" || "${2}" == --* ]]; then
        printf 'ERROR: --seal-kek requires <escrow-pub-file-or-b64>\n' >&2
        exit 1
      fi
      ESCROW_ARG="$2"
      shift 2
      ;;
    --open-kek)
      set_mode "escrow-open"
      if [[ -z "${2:-}" || -z "${3:-}" || "${2}" == --* || "${3}" == --* ]]; then
        printf 'ERROR: --open-kek requires <escrow-priv-file-or-b64> <envelope-file>\n' >&2
        exit 1
      fi
      ESCROW_ARG="$2"
      ESCROW_ENVELOPE_FILE="$3"
      shift 3
      ;;
    --mode)
      set_mode "rotate"
      ROTATE_MODE="${2:-}"
      shift 2 || true
      ;;
    *)
      if [[ "${MODE}" == "escrow-open" ]]; then
        printf 'ERROR: unexpected argument after --open-kek\n' >&2
      else
        printf 'ERROR: unknown argument: %s\n' "$1" >&2
      fi
      exit 1
      ;;
  esac
done

if [[ -z "${MODE}" ]]; then
  printf 'ERROR: %s\n' "${USAGE}" >&2
  exit 1
fi
if [[ "${MODE}" == "rotate" ]]; then
  case "${ROTATE_MODE}" in
    kek|dek|all) ;;
    *)
      printf 'ERROR: --mode must be kek, dek, or all\n' >&2
      exit 1
      ;;
  esac
fi
if [[ ! -d "${DEPLOYMENT_DIR}" ]]; then
  printf 'ERROR: deployment directory not found: %s\n' "${DEPLOYMENT_DIR}" >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  printf 'ERROR: jq is required\n' >&2
  exit 1
fi

_runtime_dir="/run/user/$(id -u)"
if [[ -d "${_runtime_dir}" ]]; then
  export XDG_RUNTIME_DIR="${_runtime_dir}"
fi

CONFIG_DIR="${DEPLOYMENT_DIR}/config"
ENV_FILE="${CONFIG_DIR}/app.env"
SECRETS_FILE="${CONFIG_DIR}/app.secrets.env"
SUDO_PASSWORD=""
WORK_DIR="$(mktemp -d)"
chmod 700 "${WORK_DIR}"

cleanup() {
  unset SUDO_PASSWORD || true
  unset ESCROW_ARG ESCROW_KEY || true
  if [[ -n "${WORK_DIR:-}" && -d "${WORK_DIR}" ]]; then
    rm -rf "${WORK_DIR}"
  fi
}
trap cleanup EXIT

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "${s}"
}

clean_env_val() {
  local val="$1"
  val="${val%$'\r'}"
  val="$(trim "${val}")"
  case "${val}" in
    \"*\") val="${val#\"}"; val="${val%\"}" ;;
    \'*\') val="${val#\'}"; val="${val%\'}" ;;
  esac
  printf '%s' "${val}"
}

is_hex_kek() {
  [[ "${1:-}" =~ ^[0-9a-fA-F]{64}$ ]]
}

json_bool() {
  if [[ "$1" == "true" ]]; then
    printf 'true'
  else
    printf 'false'
  fi
}

read_file_key() {
  local file="$1" key="$2" line=""
  if [[ -r "${file}" ]]; then
    line="$(grep "^${key}=" "${file}" 2>/dev/null | head -1 | cut -d= -f2- || true)"
  elif [[ "$(id -u)" -eq 0 && -f "${file}" ]]; then
    line="$(grep "^${key}=" "${file}" 2>/dev/null | head -1 | cut -d= -f2- || true)"
  elif [[ -n "${SUDO_PASSWORD:-}" ]]; then
    line="$(printf '%s\n' "${SUDO_PASSWORD}" | sudo -S grep "^${key}=" "${file}" 2>/dev/null | head -1 | cut -d= -f2- || true)"
  fi
  clean_env_val "${line}"
}

load_runtime_env() {
  APP_POSTGRES_DB="$(read_file_key "${ENV_FILE}" APP_POSTGRES_DB)"
  if [[ -z "${APP_POSTGRES_DB}" ]]; then
    APP_POSTGRES_DB="maindb"
  fi
  APP_ENCRYPTION_KEY_SECRET_NAME="$(read_file_key "${ENV_FILE}" APP_ENCRYPTION_KEY_SECRET_NAME)"
  if [[ -z "${APP_ENCRYPTION_KEY_SECRET_NAME}" ]]; then
    APP_ENCRYPTION_KEY_SECRET_NAME="encryption_key"
  fi
}

authorize_export() {
  SUDO_PASSWORD=""
  if [[ "$(id -u)" -eq 0 ]]; then
    return 0
  fi
  if [[ ! -t 0 ]]; then
    IFS= read -r -t 2 SUDO_PASSWORD 2>/dev/null || true
  fi
  if [[ -n "${SUDO_PASSWORD:-}" ]] && printf '%s\n' "${SUDO_PASSWORD}" | sudo -S -k true >/dev/null 2>&1; then
    return 0
  fi
  unset SUDO_PASSWORD || true
  jq -nc '{status:"error",error:"Administrator privileges (sudo) are required to export the master encryption key."}'
  exit 1
}

kek_fingerprint() {
  local kek="$1"
  local out=""
  out="$(printf 'kek-fingerprint:v1' | openssl dgst -sha256 -mac HMAC -macopt "hexkey:${kek}" 2>/dev/null || true)"
  printf '%s' "${out}" | awk '{print tolower($NF)}'
}

db_running() {
  podman container inspect db --format '{{.State.Running}}' 2>/dev/null | grep -q "true"
}

psql_scalar() {
  local sql="$1"
  local out=""
  if ! db_running; then
    printf ''
    return 0
  fi
  out="$(podman exec db psql -U postgres -d "${APP_POSTGRES_DB}" -tAc "${sql}" 2>/dev/null || true)"
  printf '%s' "$(trim "${out}")"
}

secret_exists() {
  podman secret inspect "${APP_ENCRYPTION_KEY_SECRET_NAME}" >/dev/null 2>&1
}

write_secret_file() {
  local dest="$1" kek="$2" prev="${3:-}"
  umask 077
  {
    printf 'KEY=%s\n' "${kek}"
    if [[ -n "${prev}" ]]; then
      printf 'PREV=%s\n' "${prev}"
    fi
  } > "${dest}"
  chmod 600 "${dest}"
}

update_podman_secret() {
  local kek="$1" prev="${2:-}"
  local tmp_file="${WORK_DIR}/encryption_key.secret"
  write_secret_file "${tmp_file}" "${kek}" "${prev}"
  if podman secret inspect "${APP_ENCRYPTION_KEY_SECRET_NAME}" >/dev/null 2>&1; then
    podman secret rm "${APP_ENCRYPTION_KEY_SECRET_NAME}" >/dev/null || true
  fi
  podman secret create "${APP_ENCRYPTION_KEY_SECRET_NAME}" "${tmp_file}" >/dev/null
  rm -f "${tmp_file}"
}

upsert_secrets_key() {
  local key="$1" val="$2"
  local tmp=""
  tmp="$(mktemp)"
  chmod 600 "${tmp}"
  if grep -q "^${key}=" "${SECRETS_FILE}" 2>/dev/null; then
    sed -e "s|^${key}=.*|${key}=${val}|" "${SECRETS_FILE}" > "${tmp}"
  else
    cat "${SECRETS_FILE}" > "${tmp}"
    printf '%s=%s\n' "${key}" "${val}" >> "${tmp}"
  fi
  cat "${tmp}" > "${SECRETS_FILE}"
  rm -f "${tmp}"
  chmod 600 "${SECRETS_FILE}"
}

wait_unit_active() {
  local unit="$1" timeout="${2:-180}" waited=0
  while (( waited < timeout )); do
    if systemctl --user is-active --quiet "${unit}.service"; then
      return 0
    fi
    sleep 2
    waited=$((waited + 2))
  done
  return 1
}

wait_be_active_healthy() {
  local timeout="${1:-180}" waited=0 health=""
  while (( waited < timeout )); do
    if systemctl --user is-active --quiet be.service; then
      health="$(podman inspect be --format '{{if .State.Health}}{{.State.Health.Status}}{{end}}' 2>/dev/null || true)"
      if [[ "${health}" == "healthy" ]]; then
        return 0
      fi
    fi
    sleep 2
    waited=$((waited + 2))
  done
  return 1
}

restart_be_worker() {
  systemctl --user restart be.service worker.service
}

emit_status() {
  local kek="" prev="" fp="" prefix="" match="false" missing_secret="true"
  local previous_present="false" kek_present="false"
  local active_id="" staged_id="" retired_count="0"
  local data_rows="0" matching_rows="0"
  local plain_settings="0" plain_webhooks="0" plain_instance="0"
  local table_exists="0" rekey_policy=""

  load_runtime_env
  kek="$(read_file_key "${SECRETS_FILE}" APP_ENCRYPTION_KEY)"
  prev="$(read_file_key "${SECRETS_FILE}" APP_ENCRYPTION_KEY_PREVIOUS)"
  if is_hex_kek "${kek}"; then
    kek_present="true"
    fp="$(kek_fingerprint "${kek}")"
    prefix="${fp:0:8}"
  fi
  if [[ -n "${prev}" ]]; then
    previous_present="true"
  fi
  if secret_exists; then
    missing_secret="false"
  fi

  if db_running; then
    table_exists="$(psql_scalar "SELECT CASE WHEN to_regclass('app.encryption_keys') IS NULL THEN 0 ELSE 1 END")"
    if [[ "${table_exists}" == "1" ]]; then
      active_id="$(psql_scalar "SELECT COALESCE((SELECT key_id::text FROM app.encryption_keys WHERE purpose='data' AND status='active' LIMIT 1), '')")"
      rekey_policy="$(psql_scalar "SELECT json_build_object('expires_at', to_char(expires_at AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS\"Z\"'), 'operations_count', operations_count, 'max_operations', max_operations) FROM app.encryption_keys WHERE purpose='data' AND status='active' LIMIT 1")"
      staged_id="$(psql_scalar "SELECT COALESCE((SELECT key_id::text FROM app.encryption_keys WHERE purpose='data' AND status='staged' LIMIT 1), '')")"
      retired_count="$(psql_scalar "SELECT COUNT(*) FROM app.encryption_keys WHERE purpose='data' AND status='retired'")"
      data_rows="$(psql_scalar "SELECT COUNT(*) FROM app.encryption_keys WHERE purpose='data'")"
      if [[ -n "${fp}" ]]; then
        matching_rows="$(psql_scalar "SELECT COUNT(*) FROM app.encryption_keys WHERE purpose='data' AND kek_fingerprint='${fp}'")"
      fi
      [[ "${retired_count}" =~ ^[0-9]+$ ]] || retired_count="0"
      [[ "${data_rows}" =~ ^[0-9]+$ ]] || data_rows="0"
      [[ "${matching_rows}" =~ ^[0-9]+$ ]] || matching_rows="0"
      if [[ "${data_rows}" -eq 0 ]]; then
        match="true"
      elif [[ "${kek_present}" == "true" && "${matching_rows}" -eq "${data_rows}" ]]; then
        match="true"
      fi
    else
      match="true"
    fi
    plain_settings="$(psql_scalar "SELECT COUNT(*) FROM app.app_settings WHERE confidentiality = true AND jsonb_typeof(value) = 'string' AND (value #>> '{}') <> '' AND (value #>> '{}') NOT LIKE 'enc:%'")"
    plain_webhooks="$(psql_scalar "SELECT COUNT(*) FROM app.user_notification_channels WHERE channel_type = 'webhook' AND secret_value IS NOT NULL AND btrim(secret_value) <> '' AND secret_value NOT LIKE 'enc:%'")"
    plain_instance="$(psql_scalar "SELECT COUNT(*) FROM app.instance WHERE pulse_private_key IS NOT NULL AND btrim(pulse_private_key) <> '' AND pulse_private_key NOT LIKE 'enc:%'")"
  fi
  [[ "${plain_settings}" =~ ^[0-9]+$ ]] || plain_settings="0"
  [[ "${plain_webhooks}" =~ ^[0-9]+$ ]] || plain_webhooks="0"
  [[ "${plain_instance}" =~ ^[0-9]+$ ]] || plain_instance="0"
  [[ "${retired_count}" =~ ^[0-9]+$ ]] || retired_count="0"
  # Empty without an active key, or on a schema older than 0.29.25.
  if ! printf '%s' "${rekey_policy}" | jq -e 'type == "object"' >/dev/null 2>&1; then
    rekey_policy="{}"
  fi

  jq -n \
    --arg status "ok" \
    --argjson kek_present "$(json_bool "${kek_present}")" \
    --argjson previous_kek_present "$(json_bool "${previous_present}")" \
    --arg kek_fingerprint "${fp}" \
    --arg kek_fingerprint_prefix "${prefix}" \
    --argjson kek_match "$(json_bool "${match}")" \
    --argjson missing_secret "$(json_bool "${missing_secret}")" \
    --arg secret_name "${APP_ENCRYPTION_KEY_SECRET_NAME}" \
    --arg active_key_id "${active_id}" \
    --arg staged_key_id "${staged_id}" \
    --argjson retired_count "${retired_count}" \
    --argjson rekey "${rekey_policy}" \
    --argjson plaintext_app_settings "${plain_settings}" \
    --argjson plaintext_webhook_secrets "${plain_webhooks}" \
    --argjson plaintext_pulse_private_key "${plain_instance}" \
    '{
      status: $status,
      kek_present: $kek_present,
      previous_kek_present: $previous_kek_present,
      kek_fingerprint: $kek_fingerprint,
      kek_fingerprint_prefix: $kek_fingerprint_prefix,
      kek_match: $kek_match,
      missing_secret: $missing_secret,
      secret_name: $secret_name,
      active_key_id: (if $active_key_id == "" then null else ($active_key_id | tonumber) end),
      staged_key_id: (if $staged_key_id == "" then null else ($staged_key_id | tonumber) end),
      retired_count: $retired_count,
      expires_at: ($rekey.expires_at // null),
      operations_count: ($rekey.operations_count // 0),
      max_operations: ($rekey.max_operations // null),
      plaintext_counts: {
        app_settings: $plaintext_app_settings,
        webhook_secrets: $plaintext_webhook_secrets,
        pulse_private_key: $plaintext_pulse_private_key
      }
    }'
}

emit_export() {
  local kek="" fp="" prefix=""
  authorize_export
  load_runtime_env
  kek="$(read_file_key "${SECRETS_FILE}" APP_ENCRYPTION_KEY)"
  unset SUDO_PASSWORD || true
  if ! is_hex_kek "${kek}"; then
    jq -nc '{status:"error",error:"APP_ENCRYPTION_KEY is missing or invalid."}'
    exit 1
  fi
  logger -t app-security "encryption KEK exported by $(whoami)" || true
  fp="$(kek_fingerprint "${kek}")"
  prefix="${fp:0:8}"
  jq -n \
    --arg status "ok" \
    --arg kek "${kek}" \
    --arg kek_fingerprint_prefix "${prefix}" \
    '{status:$status, kek:$kek, kek_fingerprint_prefix:$kek_fingerprint_prefix}'
}

KEK_BACKUP=""
SECRET_BACKUP=""
ROTATE_FAILED=0

rollback_kek_rotation() {
  if [[ "${ROTATE_FAILED}" -ne 1 ]]; then
    return 0
  fi
  printf 'ERROR: KEK rotation failed; restoring previous secrets and podman secret\n' >&2
  if [[ -n "${KEK_BACKUP}" && -f "${KEK_BACKUP}" ]]; then
    cat "${KEK_BACKUP}" > "${SECRETS_FILE}"
    chmod 600 "${SECRETS_FILE}"
  fi
  if [[ -n "${SECRET_BACKUP}" && -f "${SECRET_BACKUP}" ]]; then
    if podman secret inspect "${APP_ENCRYPTION_KEY_SECRET_NAME}" >/dev/null 2>&1; then
      podman secret rm "${APP_ENCRYPTION_KEY_SECRET_NAME}" >/dev/null || true
    fi
    podman secret create "${APP_ENCRYPTION_KEY_SECRET_NAME}" "${SECRET_BACKUP}" >/dev/null || true
  fi
  restart_be_worker || true
}

rotate_kek() {
  local old_kek="" new_kek="" new_fp="" data_rows="" matching_rows=""
  load_runtime_env
  old_kek="$(read_file_key "${SECRETS_FILE}" APP_ENCRYPTION_KEY)"
  if ! is_hex_kek "${old_kek}"; then
    printf 'ERROR: APP_ENCRYPTION_KEY is missing or invalid\n' >&2
    exit 1
  fi
  if ! db_running; then
    printf 'ERROR: db container is not running\n' >&2
    exit 1
  fi

  KEK_BACKUP="${WORK_DIR}/app.secrets.env.bak"
  SECRET_BACKUP="${WORK_DIR}/encryption_key.secret.bak"
  cp "${SECRETS_FILE}" "${KEK_BACKUP}"
  chmod 600 "${KEK_BACKUP}"
  write_secret_file "${SECRET_BACKUP}" "${old_kek}" "$(read_file_key "${SECRETS_FILE}" APP_ENCRYPTION_KEY_PREVIOUS)"

  ROTATE_FAILED=1
  trap 'rollback_kek_rotation; cleanup' EXIT

  new_kek="$(openssl rand -hex 32)"
  printf 'rotating master encryption key...\n'
  upsert_secrets_key "APP_ENCRYPTION_KEY" "${new_kek}"
  upsert_secrets_key "APP_ENCRYPTION_KEY_PREVIOUS" "${old_kek}"
  update_podman_secret "${new_kek}" "${old_kek}"
  restart_be_worker
  if ! wait_be_active_healthy 180; then
    printf 'ERROR: be did not become active and healthy after KEK rotation\n' >&2
    exit 1
  fi
  if ! wait_unit_active worker 180; then
    printf 'ERROR: worker did not become active after KEK rotation\n' >&2
    exit 1
  fi

  new_fp="$(kek_fingerprint "${new_kek}")"
  data_rows="$(psql_scalar "SELECT COUNT(*) FROM app.encryption_keys WHERE purpose='data'")"
  matching_rows="$(psql_scalar "SELECT COUNT(*) FROM app.encryption_keys WHERE purpose='data' AND kek_fingerprint='${new_fp}'")"
  [[ "${data_rows}" =~ ^[0-9]+$ ]] || data_rows="0"
  [[ "${matching_rows}" =~ ^[0-9]+$ ]] || matching_rows="0"
  if [[ "${data_rows}" -gt 0 && "${matching_rows}" -ne "${data_rows}" ]]; then
    printf 'ERROR: wrapped DEK fingerprints do not match the new master key\n' >&2
    exit 1
  fi
  printf 'master key fingerprints verified\n'

  upsert_secrets_key "APP_ENCRYPTION_KEY_PREVIOUS" ""
  update_podman_secret "${new_kek}" ""
  restart_be_worker
  if ! wait_unit_active be 180 || ! wait_unit_active worker 180; then
    printf 'ERROR: be or worker did not become active after clearing the previous master key\n' >&2
    exit 1
  fi

  ROTATE_FAILED=0
  trap cleanup EXIT
  printf 'KEK rotation completed\n'
}

rotate_dek() {
  printf 'staging next data encryption key...\n'
  podman exec be /app/api --stage-dek
  printf 'activating staged data encryption key...\n'
  podman exec be /app/api --rotate-dek
  systemctl --user restart be.service worker.service
  if ! wait_be_active_healthy 180; then
    printf 'ERROR: be did not become active and healthy after DEK rotation\n' >&2
    exit 1
  fi
  if ! wait_unit_active worker 180; then
    printf 'ERROR: worker did not become active after DEK rotation\n' >&2
    exit 1
  fi
  printf 'DEK rotation completed\n'
}

print_incident_checklist() {
  printf '\nPost-incident checklist:\n'
  printf '  1. Rotate the SMTP password at the mail provider.\n'
  printf '  2. Rotate bot webhook signing secrets.\n'
  printf '  3. Take a fresh encrypted backup.\n'
}

ESCROW_ALGORITHM="MLKEM1024P384-HKDFSHA512-AES256GCM"
ESCROW_KEY=""

escrow_die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

# is_escrow_b64 matches the exact base64 shape of an MLKEM1024-P384 key:
# 2220 characters for the 1665-byte public key, 44 for the 32-byte private key.
is_escrow_b64() {
  local LC_ALL=C
  local kind="$1" value="$2"
  if [[ "${kind}" == "public" ]]; then
    [[ ${#value} -eq 2220 && "${value}" != *[!A-Za-z0-9+/]* ]]
  else
    [[ ${#value} -eq 44 && "${value}" == *= && "${value%=}" != *[!A-Za-z0-9+/]* ]]
  fi
}

# resolve_escrow_key sets ESCROW_KEY from a key file or inline base64.
# A key file holds raw base64 or the keypair JSON printed by --keygen-escrow.
# Errors never repeat the argument, because it may be private key material.
resolve_escrow_key() {
  local kind="$1" arg text key
  arg="$(trim "$2")"

  if is_escrow_b64 "${kind}" "${arg}"; then
    ESCROW_KEY="${arg}"
    return 0
  fi
  if [[ ${#arg} -ge 4096 || ! -e "${arg}" ]]; then
    escrow_die "escrow ${kind} key: file not found and value is not a valid ${ESCROW_ALGORITHM} base64 key"
  fi
  if [[ ! -f "${arg}" || ! -r "${arg}" ]]; then
    escrow_die "escrow ${kind} key path is not a readable file"
  fi

  text="$(trim "$(cat -- "${arg}")")"
  [[ -n "${text}" ]] || escrow_die "escrow ${kind} key file is empty"

  key="${text}"
  if [[ "${text}" == "{"* ]]; then
    key="$(printf '%s' "${text}" | jq -er --arg alg "${ESCROW_ALGORITHM}" --arg field "${kind}_key_b64" '
      select(((.version // 1) == 1) and ((.algorithm // $alg) == $alg))
      | .[$field] | strings' 2>/dev/null)" \
      || escrow_die "escrow ${kind} key file is not valid ${ESCROW_ALGORITHM} keypair JSON with ${kind}_key_b64"
    if [[ "${kind}" == "public" ]] && printf '%s' "${text}" | jq -e '(.private_key_b64 // "") != ""' >/dev/null 2>&1; then
      printf 'WARN: this key file also holds the escrow private key. Keep the private key offline.\n' >&2
    fi
    key="$(trim "${key}")"
  fi

  is_escrow_b64 "${kind}" "${key}" \
    || escrow_die "escrow ${kind} key file does not contain a valid ${ESCROW_ALGORITHM} key"
  ESCROW_KEY="${key}"
}

require_be_running() {
  podman container inspect be --format '{{.State.Running}}' 2>/dev/null | grep -q "true" \
    || escrow_die "be container is not running"
}

keygen_escrow() {
  require_be_running
  printf 'Store this keypair offline. Only public_key_b64 belongs on the host (config/escrow/kek_escrow.pub).\n' >&2
  podman exec be /app/api --keygen-escrow
}

# be reads the KEK from its mounted secret, so the KEK never passes through this script.
seal_kek() {
  resolve_escrow_key public "${ESCROW_ARG}"
  require_be_running
  podman exec be /app/api --seal-kek --escrow-pub "${ESCROW_KEY}"
}

# open_kek runs in a throwaway container without network or logging. Restore asks
# for the KEK after the be image is loaded and before be starts.
open_kek() {
  local envelope image inner
  resolve_escrow_key private "${ESCROW_ARG}"
  ESCROW_ARG=""

  if [[ ! -f "${ESCROW_ENVELOPE_FILE}" || ! -r "${ESCROW_ENVELOPE_FILE}" ]]; then
    escrow_die "escrow envelope file not found or not readable"
  fi
  envelope="$(jq -ce 'select(type == "object")' "${ESCROW_ENVELOPE_FILE}" 2>/dev/null)" \
    || escrow_die "escrow envelope file is not valid JSON"

  image="$(read_file_key "${ENV_FILE}" APP_BE_IMAGE)"
  if [[ -z "${image}" ]]; then
    image="$(podman container inspect be --format '{{.Image}}' 2>/dev/null || true)"
  fi
  [[ -n "${image}" ]] || escrow_die "APP_BE_IMAGE is not set in ${ENV_FILE}"
  podman image exists "${image}" || escrow_die "be image is not available locally: ${image}"

  # stdin carries the private key on the first line, then the envelope.
  # /app/api needs both as files; they live only in the container tmpfs.
  inner='
umask 077
IFS= read -r priv || exit 1
printf "%s" "${priv}" > /tmp/escrow.priv || exit 1
unset priv
cat > /tmp/escrow.json || exit 1
exec /app/api --open-kek --escrow-priv /tmp/escrow.priv --escrow-file /tmp/escrow.json
'
  printf '%s\n%s\n' "${ESCROW_KEY}" "${envelope}" | podman run --rm -i \
    --pull=never --network=none --log-driver=none \
    --read-only --tmpfs /tmp --security-opt no-new-privileges \
    --entrypoint /bin/sh "${image}" -c "${inner}"
}

case "${MODE}" in
  escrow-keygen)
    keygen_escrow
    ;;
  escrow-seal)
    seal_kek
    ;;
  escrow-open)
    open_kek
    ;;
  status)
    emit_status
    ;;
  export)
    emit_export
    ;;
  rotate)
    case "${ROTATE_MODE}" in
      kek)
        rotate_kek
        ;;
      dek)
        rotate_dek
        ;;
      all)
        rotate_kek
        rotate_dek
        print_incident_checklist
        ;;
    esac
    ;;
esac
