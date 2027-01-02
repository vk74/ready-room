#!/usr/bin/env bash
#
# Version: 0.29.27
# Purpose: Renew the internal PKI service certificates on a schedule and restart
#   the running containers that use them.
# Deployment file: renew-internal-pki.sh
# Logic: app-internal-pki-renew.timer runs this script once a day. It reads
#   APP_BE_IMAGE from config/app.env and calls gen-internal-pki.sh for
#   config/state/internal-pki. The generator renews a service certificate when
#   30 days or less of its validity remain and replaces the changed Podman
#   secrets. Running containers keep their copy of those secrets, so after
#   certificates or secrets changed the active internal mTLS units are
#   restarted: db, state, and fs first, then be, worker, and reverse-proxy once
#   PostgreSQL is ready, then pgadmin. Stopped units stay stopped. Unchanged
#   certificates and secrets cause no restart.
#   The marker .restart-pending in that directory is written before the restart,
#   or when the generator fails after replacing a secret, and removed only after
#   every restart succeeded. While it exists, the next run retries the restart.
#   A run is skipped while config/updates/update.lock exists, and for an
#   installation without an internal PKI, APP_BE_IMAGE, or the generator.
# Usage: renew-internal-pki.sh <DEPLOYMENT_DIR>
# Exit codes: 0 renewed, unchanged, or skipped; 1 bad arguments, unrecognized
#   generator output, a marker that cannot be written or removed, or a failed
#   unit restart. A generator failure exits with the generator's exit code.
#
# Changes in v0.29.27:
# - Initial scheduled renewal of the internal PKI with a staged restart of the
#   active internal mTLS units.
# - Skip the run while an update holds config/updates/update.lock.
# - Restart when certificates were generated or any Podman secret was replaced.
# - The .restart-pending marker makes the next run retry a restart that failed
#   or that a partial generator failure left undone.
#

set -euo pipefail

USAGE="usage: renew-internal-pki.sh <DEPLOYMENT_DIR>"

# Keep in sync with SERVICES in gen-internal-pki.sh.
BASE_UNITS="db.service state.service fs.service"
DEPENDENT_UNITS="be.service worker.service reverse-proxy.service"
DB_READY_TIMEOUT=60

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

# Log to the journal under the app-pki tag and to stdout.
log() {
  logger -t app-pki "$*" || true
  printf '%s\n' "$*"
}

log_error() {
  logger -t app-pki -p user.err "ERROR: $*" || true
  printf 'ERROR: %s\n' "$*" >&2
}

skip() {
  printf 'nothing to renew: %s\n' "$*"
  exit 0
}

[[ $# -eq 1 && -n "${1:-}" ]] || die "${USAGE}"
DEPLOYMENT_DIR="$1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# systemctl --user and rootless Podman need the user runtime directory.
runtime_dir="/run/user/$(id -u)"
if [[ -d "${runtime_dir}" ]]; then
  export XDG_RUNTIME_DIR="${runtime_dir}"
fi

CONFIG_DIR="${DEPLOYMENT_DIR}/config"
ENV_FILE="${CONFIG_DIR}/app.env"
PKI_DIR="${CONFIG_DIR}/state/internal-pki"
# install.sh and update-5-start-and-verify.sh remove this marker after a full
# stack restart. Keep the path in sync with them.
PENDING_FILE="${PKI_DIR}/.restart-pending"

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "${s}"
}

# Strip CR, surrounding whitespace, and one pair of surrounding quotes.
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

# Succeed when generator output reports renewed certificates or a replaced
# Podman secret. Keep in sync with the stdout lines of gen-internal-pki.sh.
secrets_or_certs_changed() {
  case "$1" in
    *"OK: generated internal PKI certificates"*|*"registered secret "*) return 0 ;;
    *) return 1 ;;
  esac
}

mark_restart_pending() {
  (umask 077 && : > "${PENDING_FILE}")
}

# Wait until PostgreSQL accepts connections. Returns 1 after DB_READY_TIMEOUT seconds.
wait_db_ready() {
  local deadline=$((SECONDS + DB_READY_TIMEOUT))
  while ! podman exec db pg_isready -U postgres >/dev/null 2>&1; do
    if (( SECONDS >= deadline )); then
      return 1
    fi
    sleep 2
  done
}

FAILED_UNITS=""

# Restart the given units. A failure is recorded and does not stop later restarts.
restart_units() {
  [[ $# -gt 0 ]] || return 0
  log "restarting $*"
  if ! systemctl --user restart "$@"; then
    log_error "failed to restart $*"
    FAILED_UNITS="${FAILED_UNITS} $*"
  fi
}

main() {
  local be_image="" output="" rc=0 u
  local -a base_active=() dependent_active=()
  local db_restarted=0
  local had_pending=0

  # An update replaces the kit, the Podman secrets, and the running services.
  if [[ -e "${CONFIG_DIR}/updates/update.lock" ]]; then
    skip "update in progress (${CONFIG_DIR}/updates/update.lock)"
  fi

  [[ -e "${PKI_DIR}/ca.crt" ]] || skip "${PKI_DIR}/ca.crt not found"
  if [[ -f "${ENV_FILE}" ]]; then
    [[ -r "${ENV_FILE}" ]] || die "cannot read ${ENV_FILE}"
    be_image="$(grep '^APP_BE_IMAGE=' "${ENV_FILE}" | head -1 | cut -d= -f2- || true)"
    be_image="$(clean_env_val "${be_image}")"
  fi
  [[ -n "${be_image}" ]] || skip "APP_BE_IMAGE is not set in ${ENV_FILE}"
  [[ -f "${SCRIPT_DIR}/gen-internal-pki.sh" ]] || skip "${SCRIPT_DIR}/gen-internal-pki.sh not found"

  if [[ -f "${PENDING_FILE}" ]]; then
    had_pending=1
  fi

  # stderr goes straight to the journal.
  output="$("${SCRIPT_DIR}/gen-internal-pki.sh" "${PKI_DIR}" "${be_image}")" || rc=$?
  if [[ "${rc}" -ne 0 ]]; then
    [[ -z "${output}" ]] || printf '%s\n' "${output}" >&2
    log_error "gen-internal-pki.sh failed with exit code ${rc}"
    # No restart now: a certificate and its key may be out of sync.
    if [[ "${output}" == *"registered secret "* ]]; then
      if mark_restart_pending; then
        log_error "some internal PKI secrets were already replaced; restart is pending (${PENDING_FILE}) and will run after the next successful renewal"
      else
        log_error "some internal PKI secrets were already replaced and ${PENDING_FILE} could not be written; restart the stack after fixing the cause"
      fi
    fi
    exit "${rc}"
  fi

  case "${output}" in
    *"OK: generated internal PKI certificates"*|*"OK: reused internal PKI certificates"*) ;;
    *)
      log_error "unrecognized gen-internal-pki.sh output: ${output}"
      if secrets_or_certs_changed "${output}"; then
        mark_restart_pending
      fi
      exit 1
      ;;
  esac

  printf '%s\n' "${output}"
  if secrets_or_certs_changed "${output}"; then
    mark_restart_pending
    log "internal PKI certificates or secrets renewed from ${PKI_DIR}; restarting active services"
  elif [[ "${had_pending}" -eq 1 ]]; then
    log "retrying the pending restart (${PENDING_FILE}) of active services"
  else
    exit 0
  fi

  # Collect both groups before any restart. A dependent unit that drops into
  # auto-restart while db is down still needs the new certificates.
  for u in ${BASE_UNITS}; do
    if systemctl --user is-active --quiet "${u}"; then
      base_active+=("${u}")
      if [[ "${u}" == "db.service" ]]; then
        db_restarted=1
      fi
    fi
  done
  for u in ${DEPENDENT_UNITS}; do
    if systemctl --user is-active --quiet "${u}"; then
      dependent_active+=("${u}")
    fi
  done

  if [[ ${#base_active[@]} -gt 0 ]]; then
    restart_units "${base_active[@]}"
  fi
  if [[ "${db_restarted}" -eq 1 ]] && ! wait_db_ready; then
    log "WARNING: database was not ready within ${DB_READY_TIMEOUT}s; continuing with the remaining services"
  fi
  if [[ ${#dependent_active[@]} -gt 0 ]]; then
    restart_units "${dependent_active[@]}"
  fi

  # pgAdmin runs on demand. A stopped pgAdmin stays stopped.
  if systemctl --user is-active --quiet pgadmin.service; then
    restart_units pgadmin.service
  fi

  if [[ -n "${FAILED_UNITS}" ]]; then
    log_error "restart failed for:${FAILED_UNITS}. The next run retries the restart (${PENDING_FILE}). To retry now run: systemctl --user restart${FAILED_UNITS}"
    exit 1
  fi
  rm -f "${PENDING_FILE}"
  log "internal PKI renewal completed"
}

main
