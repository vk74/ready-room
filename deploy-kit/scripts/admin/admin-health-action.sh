#!/usr/bin/env bash
#
# Version: 0.28.12
# Purpose: Run one admin health action against a deployment.
# File: admin-health-action.sh
# Logic: container-healthcheck, container-restart, container-start, and
#        container-stop take a unit name. container-logs takes a unit name and
#        an optional line count (80, 200, or 500). stack-apply-restart re-renders
#        Quadlet units through install.sh __cockpit_apply_restart. host-repair
#        reads an optional sudo password from a non-terminal stdin and passes
#        --sudo-mode to the host sync, firewall, and Cockpit panel scripts.
#
# Changes in v0.28.12:
# - container-start and container-stop start or stop one unit.
# - container-logs accepts 80, 200, or 500 lines and falls back to the user journal when the container has no Podman log.
#
# Changes in v0.28.11:
# - Initial health actions for the admin panel.
#

set -euo pipefail

usage() {
  printf '%s\n' "usage: admin-health-action.sh <deployment-dir> <action> [target] [lines]" >&2
  printf '%s\n' "actions: container-healthcheck, container-start, container-stop, container-restart, container-logs, stack-apply-restart, host-repair" >&2
}

if [[ $# -lt 2 ]]; then
  usage
  exit 1
fi

DEPLOYMENT_DIR="$1"
ACTION="$2"
TARGET="${3:-}"

if [[ ! -d "${DEPLOYMENT_DIR}" ]]; then
  printf 'ERROR: deployment directory not found: %s\n' "${DEPLOYMENT_DIR}" >&2
  exit 1
fi

_runtime_dir="/run/user/$(id -u)"
if [[ -d "${_runtime_dir}" ]]; then
  export XDG_RUNTIME_DIR="${_runtime_dir}"
fi

cleanup_password() {
  unset SUDO_PASSWORD || true
}
trap cleanup_password EXIT

require_unit() {
  if [[ ! "${TARGET}" =~ ^(reverse-proxy|fe|be|db|state|fs|worker|pgadmin)$ ]]; then
    printf 'ERROR: invalid container target: %s\n' "${TARGET:-}" >&2
    exit 1
  fi
}

trim_ends() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "${s}"
}

container_healthcheck() {
  local unit="$1"
  local hc_out="" hc_rc=0 status="" log_json="" last=""
  # hc_rc is the healthcheck command status. The script exit follows inspected health.
  hc_out="$(podman healthcheck run "${unit}" 2>&1)" || hc_rc=$?
  if [[ -n "${hc_out}" ]]; then
    printf '%s\n' "${hc_out}"
  fi
  if ! podman inspect "${unit}" --format 'Health status: {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}} (failing streak: {{if .State.Health}}{{.State.Health.FailingStreak}}{{else}}0{{end}})' 2>/dev/null; then
    printf 'Health status: unknown (container inspect failed)\n' >&2
    exit 1
  fi
  if command -v jq >/dev/null 2>&1; then
    log_json="$(podman inspect "${unit}" --format '{{if .State.Health}}{{json .State.Health.Log}}{{else}}null{{end}}' 2>/dev/null || printf 'null')"
    last="$(printf '%s' "${log_json}" | jq -r 'if type=="array" and length>0 then (.[-1].Output // "") else "" end' 2>/dev/null || true)"
    last="$(trim_ends "${last}")"
    if [[ -n "${last}" ]]; then
      printf '%s\n' "${last}"
    fi
  fi
  status="$(podman inspect "${unit}" --format '{{if .State.Health}}{{.State.Health.Status}}{{end}}' 2>/dev/null || true)"
  if [[ "${status}" == "healthy" ]]; then
    exit 0
  fi
  exit 1
}

container_restart() {
  local unit="$1"
  local deadline state=""
  printf '[app] restarting %s.service...\n' "${unit}"
  systemctl --user restart "${unit}.service"
  deadline=$((SECONDS + 20))
  while true; do
    state="$(systemctl --user is-active "${unit}.service" 2>/dev/null || true)"
    if [[ "${state}" == "active" ]]; then
      break
    fi
    if [[ "${SECONDS}" -ge "${deadline}" ]]; then
      break
    fi
    sleep 1
  done
  podman healthcheck run "${unit}" >/dev/null 2>&1 || true
  if [[ "${state}" == "active" ]]; then
    printf '[✓] %s.service is active\n' "${unit}"
    return 0
  fi
  printf 'error: %s.service did not become active within 20s (state: %s)\n' "${unit}" "${state:-unknown}" >&2
  exit 1
}

container_start() {
  local unit="$1"
  local deadline state=""
  printf '[app] starting %s.service...\n' "${unit}"
  systemctl --user start "${unit}.service"
  deadline=$((SECONDS + 30))
  while true; do
    state="$(systemctl --user is-active "${unit}.service" 2>/dev/null || true)"
    if [[ "${state}" == "active" ]]; then
      break
    fi
    if [[ "${SECONDS}" -ge "${deadline}" ]]; then
      break
    fi
    sleep 1
  done
  if [[ "${state}" == "active" ]]; then
    printf '[✓] %s.service is active\n' "${unit}"
    return 0
  fi
  printf 'error: %s.service did not become active within 30s (state: %s)\n' "${unit}" "${state:-unknown}" >&2
  exit 1
}

container_stop() {
  local unit="$1"
  printf '[app] stopping %s.service...\n' "${unit}"
  systemctl --user stop "${unit}.service"
  printf '[✓] %s.service stopped\n' "${unit}"
}

container_logs() {
  local unit="$1"
  local lines="${2:-200}"
  case "${lines}" in
    80|200|500) ;;
    *) lines=200 ;;
  esac
  printf '=== Last %s log lines for %s ===\n' "${lines}" "${unit}"
  if podman container exists "${unit}" >/dev/null 2>&1; then
    podman logs --tail "${lines}" "${unit}" 2>&1 || true
    return 0
  fi
  journalctl --user -u "${unit}.service" -n "${lines}" --no-pager 2>&1 || true
}

stack_apply_restart() {
  local unit state
  printf '[app] re-rendering Quadlet templates and restarting application stack...\n'
  bash "${DEPLOYMENT_DIR}/install.sh" __cockpit_apply_restart
  for unit in db fs state be fe reverse-proxy worker; do
    state="$(podman inspect "${unit}" --format '{{.State.Status}}' 2>/dev/null || true)"
    if [[ "${state}" == "running" ]]; then
      podman healthcheck run "${unit}" >/dev/null 2>&1 || true
    fi
  done
}

host_repair() {
  local SUDO_MODE="nopasswd"
  if [[ ! -t 0 ]]; then
    IFS= read -r -t 2 SUDO_PASSWORD 2>/dev/null || true
  fi
  if [[ -n "${SUDO_PASSWORD:-}" ]]; then
    export SUDO_PASSWORD
    SUDO_MODE="password"
  else
    SUDO_MODE="nopasswd"
  fi
  bash "${DEPLOYMENT_DIR}/scripts/host/sync-host-prerequisites.sh" "${DEPLOYMENT_DIR}" --sudo-mode="${SUDO_MODE}"
  bash "${DEPLOYMENT_DIR}/scripts/host/ufw-delete-rules.sh" --sudo-mode="${SUDO_MODE}"
  bash "${DEPLOYMENT_DIR}/scripts/host/ufw-add-rules.sh" "${DEPLOYMENT_DIR}/config/app.env" --sudo-mode="${SUDO_MODE}"
  bash "${DEPLOYMENT_DIR}/scripts/host/cockpit-panel-sync.sh" "${DEPLOYMENT_DIR}" --sudo-mode="${SUDO_MODE}"
  unset SUDO_PASSWORD || true
}

case "${ACTION}" in
  container-healthcheck)
    require_unit
    container_healthcheck "${TARGET}"
    ;;
  container-restart)
    require_unit
    container_restart "${TARGET}"
    ;;
  container-start)
    require_unit
    container_start "${TARGET}"
    ;;
  container-stop)
    require_unit
    container_stop "${TARGET}"
    ;;
  container-logs)
    require_unit
    container_logs "${TARGET}" "${4:-200}"
    ;;
  stack-apply-restart)
    stack_apply_restart
    ;;
  host-repair)
    host_repair
    ;;
  *)
    printf 'ERROR: unknown action: %s\n' "${ACTION}" >&2
    usage
    exit 1
    ;;
esac
