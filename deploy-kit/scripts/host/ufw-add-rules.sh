#!/usr/bin/env bash
#
# Version: 0.28.11
# Purpose: Add UFW allow rules for cockpit (9090) and pgadmin (5445) from app.env. Does not remove any rules.
# File: ufw-add-rules.sh
# Backend script, called from install.sh after ufw-delete-rules.sh (guided setup or restore).
# Logic: Read APP_FIREWALL_ADMIN_ACCESS and APP_FIREWALL_ADMIN_ALLOWED from app.env; if skip or ufw missing/inactive, exit; otherwise add allow rules only.
# Optional --sudo-mode=nopasswd|password|interactive (default interactive) selects how
# privileged ufw commands run. The env file path and --sudo-mode may appear in any order.
#
# Changes in v0.28.11:
# - Accept optional --sudo-mode=nopasswd|password|interactive, defaulting to interactive.
# - Run ufw commands through do_sudo and pass --sudo-mode to ufw-ensure-active.sh.
#
# Changes in v0.26.3:
# - DEPLOYMENT_DIR is the kit root, two levels above this script (scripts/host/).
#
# Changes in v0.26.2:
# - De-brand runtime paths, filenames, and user-visible product name to application/app.
# - Read and write APP_* configuration keys.
# - UFW rules read config/app.env.
# 
# Changes in v0.25.4:
# - Default env file is config/app.env, falling back to legacy config/evi.env.
#
# Changes in v1.2.2:
# - Call ufw-ensure-active.sh before adding rules so inactive ufw is enabled first.
#
# Changes in v1.2.1:
# - Cleanup of obsolete change notes.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOYMENT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CONFIG_DIR="${DEPLOYMENT_DIR}/config"

SUDO_MODE="interactive"
TARGET_ENV=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --sudo-mode=*)
      SUDO_MODE="${1#--sudo-mode=}"
      shift
      ;;
    *)
      if [[ -z "${TARGET_ENV}" ]]; then
        TARGET_ENV="$1"
      fi
      shift
      ;;
  esac
done
if [[ -z "${TARGET_ENV}" ]]; then
  TARGET_ENV="${CONFIG_DIR}/app.env"
fi

RED=$'\033[0;31m'
YELLOW=$'\033[0;33m'
CYAN=$'\033[0;36m'
NC=$'\033[0m'

log() { printf "${CYAN}[app]${NC} %s\n" "$*"; }
info() { printf "info: %s\n" "$*"; }
warn() { printf "${YELLOW}warn:${NC} %s\n" "$*"; }

# Privileged command wrapper. password reads SUDO_PASSWORD; nopasswd refuses a prompt;
# interactive is a normal sudo (prompt allowed).
do_sudo() {
  case "$SUDO_MODE" in
    password)
      if [[ -z "${SUDO_PASSWORD:-}" ]]; then
        return 1
      fi
      echo "${SUDO_PASSWORD}" | sudo -S "$@" 2>/dev/null
      ;;
    nopasswd)
      sudo -n "$@"
      ;;
    interactive)
      sudo "$@"
      ;;
    *)
      return 1
      ;;
  esac
}

validate_ip() {
  local ip="$1"
  [[ "${ip}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

validate_cidr() {
  local cidr="$1"
  [[ "${cidr}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || return 1
  local mask="${cidr##*/}"
  [[ "${mask}" -ge 0 && "${mask}" -le 32 ]]
}

add_rules() {
  [[ -f "${TARGET_ENV}" ]] || return 0
  local access allowed
  access=$(grep "^APP_FIREWALL_ADMIN_ACCESS=" "${TARGET_ENV}" 2>/dev/null | cut -d'=' -f2- | tr -d '"' | tr -d "'" || true)
  if [[ -z "${access}" ]]; then
    access=$(grep "^APP_FIREWALL_ADMIN_ACCESS=" "${TARGET_ENV}" 2>/dev/null | cut -d'=' -f2- | tr -d '"' | tr -d "'" || true)
  fi
  [[ -z "${access}" ]] && access="skip"
  allowed=$(grep "^APP_FIREWALL_ADMIN_ALLOWED=" "${TARGET_ENV}" 2>/dev/null | cut -d'=' -f2- | tr -d '"' | tr -d "'" || true)
  if [[ -z "${allowed}" ]]; then
    allowed=$(grep "^APP_FIREWALL_ADMIN_ALLOWED=" "${TARGET_ENV}" 2>/dev/null | cut -d'=' -f2- | tr -d '"' | tr -d "'" || true)
  fi

  if [[ "${access}" == "skip" ]]; then
    info "firewall: no change (you will configure access yourself)."
    return 0
  fi

  if ! command -v ufw >/dev/null 2>&1; then
    warn "ufw not found; skipping firewall rules for cockpit."
    return 0
  fi
  if ! "${SCRIPT_DIR}/ufw-ensure-active.sh" --sudo-mode="${SUDO_MODE}"; then
    warn "ufw could not be enabled; skipping firewall rules for cockpit."
    return 0
  fi

  case "${access}" in
    localhost)
      do_sudo ufw allow from 127.0.0.1 to any port 9090 proto tcp 2>/dev/null || true
      do_sudo ufw allow from 127.0.0.1 to any port 5445 proto tcp 2>/dev/null || true
      info "firewall: cockpit/pgadmin allowed from this server only (127.0.0.1)."
      ;;
    allowed_ips)
      if [[ -z "${allowed}" ]]; then
        warn "firewall: no IPs in APP_FIREWALL_ADMIN_ALLOWED; skipping."
        return 0
      fi
      while IFS=',' read -r ip; do
        ip=$(echo "${ip}" | tr -d ' ')
        [[ -z "${ip}" ]] && continue
        if validate_ip "${ip}"; then
          do_sudo ufw allow from "${ip}" to any port 9090 proto tcp 2>/dev/null || true
          do_sudo ufw allow from "${ip}" to any port 5445 proto tcp 2>/dev/null || true
        fi
      done <<< "${allowed}"
      info "firewall: cockpit/pgadmin allowed from ${allowed}."
      ;;
    allowed_cidr)
      if [[ -z "${allowed}" ]]; then
        warn "firewall: no CIDR in APP_FIREWALL_ADMIN_ALLOWED; skipping."
        return 0
      fi
      if validate_cidr "${allowed}"; then
        do_sudo ufw allow from "${allowed}" to any port 9090 proto tcp 2>/dev/null || true
        do_sudo ufw allow from "${allowed}" to any port 5445 proto tcp 2>/dev/null || true
        info "firewall: cockpit/pgadmin allowed from ${allowed}."
      else
        warn "firewall: invalid CIDR ${allowed}; skipping."
      fi
      ;;
    any)
      do_sudo ufw allow 9090/tcp 2>/dev/null || true
      do_sudo ufw allow 5445/tcp 2>/dev/null || true
      info "firewall: cockpit/pgadmin allowed from any computer (not recommended)."
      ;;
    *)
      warn "firewall: unknown APP_FIREWALL_ADMIN_ACCESS=${access}; no rules applied."
      ;;
  esac
}

case "${SUDO_MODE}" in
  nopasswd|password|interactive) ;;
  *)
    warn "unknown sudo mode: ${SUDO_MODE}"
    exit 1
    ;;
esac

add_rules
