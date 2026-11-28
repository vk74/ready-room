#!/usr/bin/env bash
#
# Version: 0.28.11
# Purpose: Remove all existing UFW rules for cockpit (9090) and pgadmin (5445). Does not add any rules.
# File: ufw-delete-rules.sh
# Backend script, called from install.sh before ufw-add-rules.sh (guided setup or restore). Same workflow for first run and reconfigure.
# Logic: Repeatedly find highest rule number for 9090/5445, delete it (print each removal), re-query until none left. Parse with line-start sed pattern.
# Optional --sudo-mode=nopasswd|password|interactive (default interactive) selects how
# privileged ufw commands run.
#
# Changes in v0.28.11:
# - Accept optional --sudo-mode=nopasswd|password|interactive, defaulting to interactive.
# - Run ufw commands through do_sudo.
#
# Changes in v0.26.2:
# - De-brand runtime paths, filenames, and user-visible product name to application/app.
#
# Changes in v1.2.1:
# - Cleanup of obsolete change notes.
#
# Changes in v1.0.1:
# - Fixed pipeline: wrap "grep ... || true" in subshell so output is piped to sed; rules are now correctly found and removed on reconfigure.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SUDO_MODE="interactive"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --sudo-mode=*)
      SUDO_MODE="${1#--sudo-mode=}"
      shift
      ;;
    *)
      shift
      ;;
  esac
done

CYAN=$'\033[0;36m'
YELLOW=$'\033[0;33m'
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

case "${SUDO_MODE}" in
  nopasswd|password|interactive) ;;
  *)
    warn "unknown sudo mode: ${SUDO_MODE}"
    exit 1
    ;;
esac

# Delete existing rules for 9090 and 5445 by rule number. Re-query after each delete (numbers shift). Print each removal.
delete_app_admin_rules() {
  if ! command -v ufw >/dev/null 2>&1; then
    return 0
  fi
  if ! do_sudo ufw status 2>/dev/null | grep -q "Status: active"; then
    return 0
  fi
  log "removing existing UFW rules for cockpit (9090) and pgadmin (5445)..."
  local max_n iter=0
  while [[ "${iter}" -lt 20 ]]; do
    max_n=$(do_sudo ufw status numbered 2>/dev/null | (grep -E '(9090|5445)/' || true) | sed -n 's/^[[:space:]]*\[[[:space:]]*\([0-9][0-9]*\)\].*/\1/p' | sort -rn | head -1)
    [[ -z "${max_n}" ]] || [[ ! "${max_n}" =~ ^[0-9]+$ ]] && break
    info "removing rule ${max_n}"
    do_sudo ufw --force delete "${max_n}" 2>/dev/null || true
    iter=$((iter + 1))
  done
  if [[ "${iter}" -eq 0 ]]; then
    info "no existing rules for 9090/5445 to remove."
  fi
}

delete_app_admin_rules
