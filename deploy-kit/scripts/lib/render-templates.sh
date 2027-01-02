#!/usr/bin/env bash
#
# Version: 0.29.26
# Purpose: Shared template rendering functions for application deploy and update processes.
# Deployment file: render-templates.sh
# Logic: Sourced by install.sh and apply-update.sh. Provides functions to render quadlet templates,
#        Caddyfile, compute MemoryMax blocks, apply the state memory percentage, and render valkey.conf.
#        deploy_reconcile_env_from_template rebuilds an env file from a template skeleton, preserving
#        configured values for keys the template still defines. deploy_sync_system_env_keys_from_template
#        rewrites system-locked constants so they match the template. All APP_* env vars must be loaded
#        before calling the render functions.
#
# Required variables before source (contract):
#   TPL_DIR         — path to quadlet-templates/ directory
#   PROXY_DIR       — path to reverse-proxy/ directory (Caddyfile templates)
#   DEPLOY_KIT_DIR  — path to deploy kit root (for pgadmin template and db/pg_hba.conf)
#   APP_QUADLET_DIR — path to ~/.config/containers/systemd/
#   APP_STATE_DIR   — path to config/state/ directory
#   TLS_DIR         — path to config/tls/ directory
#
# Changes in v0.29.26:
# - deploy_render_quadlets() copies db/pg_hba.conf to ${APP_STATE_DIR}/db/pg_hba.conf through deploy_install_pg_hba_conf() and fails when the source is missing or cannot be copied.
#
# Changes in v0.29.24:
# - deploy_render_caddyfile() adds the global option key_type p384 in letsencrypt mode, so ACME certificates use ECDSA P-384 keys.
#
# Changes in v0.29.21:
# - Add APP_ENCRYPTION_KEY_SECRET_NAME to deploy_render_template_file() keys and to deploy_is_system_locked_env_key().
#
# Changes in v0.28.14:
# - Add deploy_is_system_locked_env_key() and deploy_sync_system_env_keys_from_template() so system-owned constants in config/app.env stay aligned with env/app.template.env across updates while user-configurable keys keep their instance values.
#
# Changes in v0.28.11:
# - After rendering Quadlet units, chmod 600 the .container files and config/app.secrets.env so Environment credentials stay owner-readable.
# - deploy_reconcile_env_from_template rebuilds an env file from the template line skeleton, preserving configured values for keys the template still defines and recording added and retired keys.
# - Emit separate Quadlet [Volume] keys (Driver=local, Type=none, Device=..., Options=bind) in APP_DATA_VOLUME_OPTIONS_DB, APP_DATA_VOLUME_OPTIONS_STATE, and APP_DATA_VOLUME_OPTIONS_FS.
#
# Changes in v0.28.9:
# - APP_FS_DATA_PATH=system renders the file-storage volume as the default named volume, even when APP_DATA_PATH is an external disk.
# - State memory is a percentage of host RAM (default 10%). Valkey maxmemory is half of that container limit, minimum 50mb. Legacy sizes 256m, 512m, 1g, 2g, 4g, and 8g are treated as 10%.
# - Container limit blocks emit systemd MemoryMax= and ignore CPU limit arguments.
# - Quadlet rendering substitutes APP_LIMIT_MEM_STATE and defaults an empty value to 10%.
#
# Changes in v0.28.6:
# - Host RAM GiB adds 0.75 GiB before flooring so a 4 GB VM that reports about 3.3–3.9 GiB counts as 4.
# - The low-RAM warning text is "ram < 4gb" when measured RAM is at least 2 GiB and below 4 GiB.
#
# Changes in v0.27.2:
# - Add APP_INSTALL_REPO to deploy_render_template_file() keys (worker quadlet).
#
# Changes in v0.26.2:
# - De-brand runtime paths, filenames, and user-visible product name to application/app.
# - Read and write APP_* configuration keys.
# - Template substitution uses APP_* values only.
# 
# Changes in v0.23.9:
# - Render state.volume and compute EVI_DATA_VOLUME_OPTIONS_STATE (EVI_DATA_PATH/state)
#   so evi-state persists AOF on the named volume state_data.
# - Five-step host-RAM ladder for evi-state (test/compact/medium/large/xlarge) persisted
#   as APP_LIMIT_MEM_STATE; a leftover pre-rename state-mem key is adopted then dropped.
#   valkey.conf maxmemory is derived on each render ({{APP_VALKEY_MAXMEMORY}}).
#   Host RAM < 2 GiB hard-stops (deploy_check_host_mem); 2–4 GiB warns (test).
#   compact (512m) maxmemory is 200mb.
#   Disk headroom is warned when EVI_DATA_PATH is set (2× maxmemory); the profile is unchanged.
#
# Changes in v0.23.4:
# - Added EVI_GITHUB_TOKEN to deploy_render_template_file() keys (worker quadlet).
#
# Changes in v1.5.3:
# - Render EVI_NETWORK_SUBNET / EVI_NETWORK_GATEWAY (pinned internal network CIDR) and
#   EVI_TRUSTED_PROXY_CIDRS (backend real client-IP extraction) into templates.
#
# Changes in v1.5.2:
# - Added EVI_FS_VOLUME_MAX_GB / EVI_FS_VOLUME_MAX to template rendering (fs.container -volume.max).
#
# Changes in v1.5.1:
# - Added EVI_FS_DATA_PATH support for FS volume bind-mount placement.
# - FS volume options now use EVI_FS_DATA_PATH when set, with fallback to EVI_DATA_PATH.
#
# Changes in v1.5.0:
# - Renamed EVI_FS_* to EVI_FS_* throughout; renamed EVI_LIMIT_*_FS to EVI_LIMIT_*_FS;
#   renamed fs.container/fs.volume to fs.container/fs.volume in render list;
#   renamed EVI_DATA_VOLUME_OPTIONS_FS to EVI_DATA_VOLUME_OPTIONS_FS;
#   updated data path from EVI_DATA_PATH/assets to EVI_DATA_PATH/fs.
#
# Changes in v1.4.0:
# - Fixed network quadlet filename: network -> network.network in deploy_render_quadlets().
#   Podman Quadlet requires the .network extension to recognise the file as a network unit
#   and generate network.service. Without the extension the file was silently ignored,
#   causing all containers to fail with "Unit network.service not found".
#
# Changes in v1.3.0:
# - Renamed network quadlet file: evi.network -> network (deploy_render_quadlets).
#
# Changes in v1.2.0:
# - Updated deploy_render_quadlets() to use short-named quadlet template files
#   (db.container, be.container, fe.container, state.container, worker.container,
#    fs.container, reverse-proxy.container, pgadmin.container, db.volume, fs.volume).
#
# Changes in v1.1.0:
# - Added EVI_DATA_PATH to deploy_render_template_file() keys array for volume template rendering.
# - Added EVI_DATA_VOLUME_OPTIONS computed block for conditional bind-mount in volume quadlets.
# - deploy_render_quadlets(): computes EVI_DATA_VOLUME_OPTIONS from EVI_DATA_PATH before rendering.
#
# Changes in v1.0.0:
# - Extracted from install.sh: deploy_compute_limits_block, deploy_prepare_proxy_tls_mounts,
#   deploy_render_template_file, deploy_render_caddyfile, deploy_render_quadlets.
#

# Callers may set either the current name or the legacy name.
APP_QUADLET_DIR="${APP_QUADLET_DIR:-}"
APP_STATE_DIR="${APP_STATE_DIR:-}"

# --- Validate required path variables (call before deploy_render_quadlets / deploy_render_caddyfile) ---
render_validate_paths() {
  local missing=0
  for var in TPL_DIR PROXY_DIR DEPLOY_KIT_DIR APP_QUADLET_DIR APP_STATE_DIR TLS_DIR; do
    if [[ -z "${!var:-}" ]]; then
      echo "render-templates.sh: required variable ${var} is not set" >&2
      missing=1
    fi
  done
  return $missing
}

# Host RAM in GiB. Linux VMs provisioned with N GB often report MemTotal below
# that size because of kernel and hypervisor reservations (a 4 GB VM can report
# about 3.3–3.9 GiB, for example 3480248 kB). Add 0.75 GiB (786432 kB) before
# dividing so those hosts resolve to the provisioned size: 4 GB VMs at or above
# 3.25 GiB become 4, 8 GB VMs become 8, while 2 GB stays 2, 3 GB stays 3, and
# 1 GB stays 1. APP_HOST_MEM_GIB, when set and non-empty, is returned unchanged.
deploy_host_mem_gib() {
  if [[ -n "${APP_HOST_MEM_GIB:-}" ]]; then
    printf '%s\n' "${APP_HOST_MEM_GIB}"
    return 0
  fi
  local mem_kb
  mem_kb="$(awk '/^MemTotal:/ { print $2; exit }' /proc/meminfo)"
  printf '%s\n' "$(((mem_kb + 786432) / 1024 / 1024))"
}

# < 2: print fail to stderr, return 1 (no exit). 2 ≤ x < 4: WARN "ram < 4gb", return 0. Else return 0.
deploy_check_host_mem() {
  local host_gib
  host_gib="$(deploy_host_mem_gib)"
  if [[ "${host_gib}" -lt 2 ]]; then
    printf 'host ram < 2gb (minimum 2gb). deployment stopped.\n' >&2
    return 1
  fi
  if [[ "${host_gib}" -lt 4 ]]; then
    printf 'WARN: ram < 4gb: suitable for testing, not recommended for production\n' >&2
  fi
  return 0
}

# Host RAM in KiB. APP_HOST_MEM_GIB, when set, is converted exactly (no 0.75 GiB
# tolerance — that adjustment belongs to deploy_host_mem_gib). Missing or
# unreadable MemTotal falls back to 4 GiB (4194304 KiB).
deploy_host_mem_kb() {
  if [[ -n "${APP_HOST_MEM_GIB:-}" ]]; then
    printf '%s\n' "$((APP_HOST_MEM_GIB * 1024 * 1024))"
    return 0
  fi
  local mem_kb
  mem_kb="$(awk '/^MemTotal:/ { print $2; exit }' /proc/meminfo 2>/dev/null || true)"
  if [[ -z "${mem_kb}" || ! "${mem_kb}" =~ ^[0-9]+$ ]]; then
    mem_kb=4194304
  fi
  printf '%s\n' "${mem_kb}"
}

# Valkey maxmemory is 50% of the container memory limit, minimum 50mb.
# Empty and legacy ladder sizes (256m|512m|1g|2g|4g|8g) are treated as 10%.
# A percentage argument uses host RAM. Any other string warns and returns 50mb.
deploy_state_maxmemory_for_limit() {
  local limit="${1:-10%}"
  local pct mem_kb limit_mb maxmem_mb
  case "${limit}" in
    ""|256m|512m|1g|2g|4g|8g) limit="10%" ;;
  esac
  if [[ "${limit}" =~ ^([0-9]+)%$ ]]; then
    pct="${BASH_REMATCH[1]}"
    mem_kb="$(deploy_host_mem_kb)"
    limit_mb=$((mem_kb * pct / 100 / 1024))
    maxmem_mb=$((limit_mb / 2))
    [[ "${maxmem_mb}" -lt 50 ]] && maxmem_mb=50
    printf '%s\n' "${maxmem_mb}mb"
    return 0
  fi
  printf 'WARN: unknown APP_LIMIT_MEM_STATE=%s; using maxmemory 50mb\n' "${limit}" >&2
  printf '%s\n' "50mb"
}

# Empty or a legacy ladder size becomes 10% (return 0). Any other value is left
# unchanged (return 1).
deploy_apply_state_memory_profile() {
  case "${APP_LIMIT_MEM_STATE:-}" in
    ""|256m|512m|1g|2g|4g|8g)
      export APP_LIMIT_MEM_STATE="10%"
      return 0
      ;;
  esac
  return 1
}

# Idempotent APP_LIMIT_MEM_STATE= write.
# Portable tmp+sed (not GNU sed -i). Always persist, including when APP was already set.
deploy_persist_limit_mem_state() {
  local env_file="$1"
  local val="${APP_LIMIT_MEM_STATE:-}"
  if [[ ! -f "${env_file}" ]]; then
    printf 'APP_LIMIT_MEM_STATE=%s\n' "${val}" > "${env_file}"
    return 0
  fi
  local tmp
  tmp="$(mktemp)"
  if grep -q '^APP_LIMIT_MEM_STATE=' "${env_file}"; then
    sed -e "s|^APP_LIMIT_MEM_STATE=.*|APP_LIMIT_MEM_STATE=${val}|" \
        "${env_file}" > "${tmp}"
  else
    cat "${env_file}" > "${tmp}"
    printf 'APP_LIMIT_MEM_STATE=%s\n' "${val}" >> "${tmp}"
  fi
  cat "${tmp}" > "${env_file}"
  rm -f "${tmp}"
}

# Warn (stderr) if APP_DATA_PATH/state free bytes < 2 × derived maxmemory.
# Does not change the profile. Skips the default named volume (APP_DATA_PATH empty).
deploy_warn_state_disk_if_needed() {
  [[ -n "${APP_DATA_PATH:-}" ]] || return 0
  local state_dir="${APP_DATA_PATH:-}/state"
  mkdir -p "${state_dir}" 2>/dev/null || true
  local maxmem num unit maxmem_bytes need_bytes free_bytes
  maxmem="$(deploy_state_maxmemory_for_limit "${APP_LIMIT_MEM_STATE:-}")"
  if [[ "${maxmem}" =~ ^([0-9]+)([a-zA-Z]+)$ ]]; then
    num="${BASH_REMATCH[1]}"
    unit="${BASH_REMATCH[2]}"
    case "${unit}" in
      kb|k|KB|K) maxmem_bytes=$((num * 1024)) ;;
      mb|m|MB|M) maxmem_bytes=$((num * 1024 * 1024)) ;;
      gb|g|GB|G) maxmem_bytes=$((num * 1024 * 1024 * 1024)) ;;
      *) return 0 ;;
    esac
  else
    return 0
  fi
  need_bytes=$((maxmem_bytes * 2))
  free_bytes="$(df -P -B1 "${state_dir}" 2>/dev/null | awk 'NR==2 { print $4 }')"
  [[ -n "${free_bytes}" && "${free_bytes}" =~ ^[0-9]+$ ]] || return 0
  if [[ "${free_bytes}" -lt "${need_bytes}" ]]; then
    printf 'WARN: free space on %s (%s bytes) is below 2× Valkey maxmemory %s (%s bytes)\n' \
      "${state_dir}" "${free_bytes}" "${maxmem}" "${need_bytes}" >&2
  fi
}

# mkdir dest dir, substitute {{APP_VALKEY_MAXMEMORY}} from current APP_LIMIT_MEM_STATE, write dst.
deploy_render_valkey_conf() {
  local src="$1" dst="$2"
  local dest_dir maxmem content
  if [[ ! -f "${src}" ]]; then
    printf 'render-templates.sh: valkey.conf template not found: %s\n' "${src}" >&2
    return 1
  fi
  dest_dir="$(dirname "${dst}")"
  mkdir -p "${dest_dir}"
  maxmem="$(deploy_state_maxmemory_for_limit "${APP_LIMIT_MEM_STATE:-}")"
  content="$(cat "${src}")"
  content="${content//\{\{APP_VALKEY_MAXMEMORY\}\}/${maxmem}}"
  printf '%s\n' "${content}" > "${dst}"
}

# MemoryMax= for [Service]. Accepts one argument (memory) or the legacy
# two-argument form (cpu, memory); the CPU argument is ignored.
# Empty → no output. N% → MemoryMax=N%. Byte sizes (512m, 1g, 2G, 512mb) →
# MemoryMax= with the unit letter uppercased (K, M, G, T). Other strings → no output.
deploy_compute_limits_block() {
  local mem unit_upper num unit
  if [[ $# -ge 2 ]]; then
    mem="$2"
  else
    mem="${1:-}"
  fi
  if [[ -z "${mem}" ]]; then
    return 0
  fi
  if [[ "${mem}" =~ ^([0-9]+)%$ ]]; then
    printf 'MemoryMax=%s\n' "${mem}"
    return 0
  fi
  if [[ "${mem}" =~ ^([0-9]+)([kKmMgGtT])[bB]?$ ]]; then
    num="${BASH_REMATCH[1]}"
    unit="${BASH_REMATCH[2]}"
    unit_upper="$(printf '%s' "${unit}" | tr '[:lower:]' '[:upper:]')"
    printf 'MemoryMax=%s%s\n' "${num}" "${unit_upper}"
  fi
}

deploy_prepare_proxy_tls_mounts() {
  if [[ "${APP_TLS_MODE:-}" == "manual" ]]; then
    export APP_TLS_CERT_IN_CONTAINER="/etc/app-tls/cert.pem"
    export APP_TLS_KEY_IN_CONTAINER="/etc/app-tls/key.pem"
    export APP_PROXY_TLS_MOUNTS=$'Volume='"${TLS_DIR}"$'/cert.pem:'"${APP_TLS_CERT_IN_CONTAINER:-}"$':ro,Z\nVolume='"${TLS_DIR}"$'/key.pem:'"${APP_TLS_KEY_IN_CONTAINER:-}"$':ro,Z\n'
  else
    export APP_PROXY_TLS_MOUNTS=""
  fi
}

deploy_render_template_file() {
  local in_file="$1" out_file="$2" content k v
  content="$(cat "${in_file}")"
  local keys=(
    APP_DOMAIN APP_ACME_EMAIL APP_TLS_MODE
    APP_HTTP_PORT APP_HTTPS_PORT
    APP_PROXY_IMAGE APP_FE_IMAGE APP_BE_IMAGE APP_DB_IMAGE APP_STATE_IMAGE APP_WORKER_IMAGE APP_FS_IMAGE
    APP_NETWORK APP_NETWORK_SUBNET APP_NETWORK_GATEWAY APP_TRUSTED_PROXY_CIDRS APP_BE_PORT APP_FE_PORT APP_DB_PORT APP_VALKEY_PORT APP_VALKEY_SECRET_NAME
    APP_FS_S3_PORT APP_FS_BUCKET APP_FS_SECRET_NAME APP_FS_ACCESS_KEY APP_FS_SECRET_KEY
    APP_ENCRYPTION_KEY_SECRET_NAME
    APP_CORS_ORIGINS
    APP_POSTGRES_DB APP_POSTGRES_USER APP_POSTGRES_PASSWORD APP_DB_PASSWORD APP_ADMIN_DB_USERNAME APP_ADMIN_DB_PASSWORD APP_SEED_DEMO_DATA
    APP_GITHUB_TOKEN APP_INSTALL_REPO
    APP_STATE_DIR APP_JWT_SECRET_NAME APP_VALKEY_PASSWORD
    APP_PGADMIN_IMAGE APP_PGADMIN_HOST APP_PGADMIN_PORT APP_PGADMIN_EMAIL
    APP_DATA_PATH APP_FS_DATA_PATH APP_FS_VOLUME_MAX_GB APP_FS_VOLUME_MAX
    APP_LIMIT_MEM_STATE
  )
  for k in "${keys[@]}"; do
    v="${!k-}"
    content="${content//\{\{${k}\}\}/${v}}"
  done
  content="${content//\{\{APP_DATA_VOLUME_OPTIONS_DB\}\}/${APP_DATA_VOLUME_OPTIONS_DB-}}"
  content="${content//\{\{APP_DATA_VOLUME_OPTIONS_FS\}\}/${APP_DATA_VOLUME_OPTIONS_FS-}}"
  content="${content//\{\{APP_DATA_VOLUME_OPTIONS_STATE\}\}/${APP_DATA_VOLUME_OPTIONS_STATE-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_PROXY\}\}/${APP_PODMANARGS_LIMITS_PROXY-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_FE\}\}/${APP_PODMANARGS_LIMITS_FE-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_BE\}\}/${APP_PODMANARGS_LIMITS_BE-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_DB\}\}/${APP_PODMANARGS_LIMITS_DB-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_STATE\}\}/${APP_PODMANARGS_LIMITS_STATE-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_WORKER\}\}/${APP_PODMANARGS_LIMITS_WORKER-}}"
  content="${content//\{\{APP_PODMANARGS_LIMITS_FS\}\}/${APP_PODMANARGS_LIMITS_FS-}}"
  content="${content//\{\{APP_PROXY_TLS_MOUNTS\}\}/${APP_PROXY_TLS_MOUNTS-}}"
  content="${content//\{\{APP_TLS_SITE_BLOCK\}\}/${APP_TLS_SITE_BLOCK-}}"
  content="${content//\{\{APP_CADDY_EMAIL_BLOCK\}\}/${APP_CADDY_EMAIL_BLOCK-}}"
  content="${content//\{\{APP_CADDY_GLOBAL_OPTIONS\}\}/${APP_CADDY_GLOBAL_OPTIONS-}}"
  content="${content//\{\{APP_HTTP_REDIRECT_BLOCK\}\}/${APP_HTTP_REDIRECT_BLOCK-}}"
  printf "%s\n" "${content}" > "${out_file}"
}

deploy_render_caddyfile() {
  local base_tpl="${PROXY_DIR}/Caddyfile.template" site_tpl=""
  if [[ "${APP_TLS_MODE:-}" == "manual" ]]; then
    export APP_CADDY_GLOBAL_OPTIONS="auto_https off"
    export APP_HTTP_REDIRECT_BLOCK=":${APP_HTTP_PORT:-} {
	redir https://${APP_DOMAIN:-}{uri} permanent
}"
    export APP_TLS_CERT_IN_CONTAINER="/etc/app-tls/cert.pem"
    export APP_TLS_KEY_IN_CONTAINER="/etc/app-tls/key.pem"
    site_tpl="${PROXY_DIR}/Caddyfile.site.manual.template"
    export APP_TLS_SITE_BLOCK="$(cat "${site_tpl}")"
    export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_TLS_CERT_IN_CONTAINER\}\}/${APP_TLS_CERT_IN_CONTAINER:-}}"
    export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_TLS_KEY_IN_CONTAINER\}\}/${APP_TLS_KEY_IN_CONTAINER:-}}"
  else
    # ACME certificates use ECDSA P-384 keys.
    export APP_CADDY_GLOBAL_OPTIONS=$'email '"${APP_ACME_EMAIL:-admin@example.com}"$'\n\tkey_type p384'
    export APP_HTTP_REDIRECT_BLOCK="http://${APP_DOMAIN:-}:${APP_HTTP_PORT:-} {
	redir https://${APP_DOMAIN:-}{uri} permanent
}"
    site_tpl="${PROXY_DIR}/Caddyfile.site.letsencrypt.template"
    export APP_TLS_SITE_BLOCK="$(cat "${site_tpl}")"
  fi
  export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_DOMAIN\}\}/${APP_DOMAIN:-}}"
  export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_HTTP_PORT\}\}/${APP_HTTP_PORT:-}}"
  export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_HTTPS_PORT\}\}/${APP_HTTPS_PORT:-}}"
  export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_BE_PORT\}\}/${APP_BE_PORT:-}}"
  export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_FE_PORT\}\}/${APP_FE_PORT:-}}"
  export APP_TLS_SITE_BLOCK="${APP_TLS_SITE_BLOCK//\{\{APP_FS_S3_PORT\}\}/${APP_FS_S3_PORT:-}}"
  deploy_render_template_file "${base_tpl}" "${APP_STATE_DIR:-}/reverse-proxy/Caddyfile"
  log "OK: rendered Caddyfile to ${APP_STATE_DIR:-}/reverse-proxy/Caddyfile"
}

# Copy the PostgreSQL client authentication rules that db.container mounts.
# The destination is rewritten in place so a running container's bind mount
# sees the new content. Mode 644 lets the postgres user (uid 999) read it.
# verify-instance.sh wraps this function to redirect dry-run output.
deploy_install_pg_hba_conf() {
  local src="$1" dst="$2"
  if [[ ! -f "${src}" ]]; then
    printf 'render-templates.sh: pg_hba.conf not found: %s\n' "${src}" >&2
    return 1
  fi
  mkdir -p "$(dirname "${dst}")" || return 1
  cp "${src}" "${dst}" || return 1
  chmod 644 "${dst}" || return 1
}

deploy_render_quadlets() {
  # Callers may run this inside an if condition, where set -e does not apply.
  deploy_install_pg_hba_conf "${DEPLOY_KIT_DIR}/db/pg_hba.conf" "${APP_STATE_DIR:-}/db/pg_hba.conf" || return 1
  export APP_LIMIT_MEM_STATE="${APP_LIMIT_MEM_STATE:-10%}"
  export APP_PODMANARGS_LIMITS_PROXY
  export APP_PODMANARGS_LIMITS_FE
  export APP_PODMANARGS_LIMITS_BE
  export APP_PODMANARGS_LIMITS_DB
  export APP_PODMANARGS_LIMITS_STATE
  export APP_PODMANARGS_LIMITS_WORKER
  export APP_PODMANARGS_LIMITS_FS
  APP_PODMANARGS_LIMITS_PROXY="$(deploy_compute_limits_block "${APP_LIMIT_MEM_PROXY-}")"
  APP_PODMANARGS_LIMITS_FE="$(deploy_compute_limits_block "${APP_LIMIT_MEM_FE-}")"
  APP_PODMANARGS_LIMITS_BE="$(deploy_compute_limits_block "${APP_LIMIT_MEM_BE-}")"
  APP_PODMANARGS_LIMITS_DB="$(deploy_compute_limits_block "${APP_LIMIT_MEM_DB-}")"
  APP_PODMANARGS_LIMITS_STATE="$(deploy_compute_limits_block "${APP_LIMIT_MEM_STATE-}")"
  APP_PODMANARGS_LIMITS_WORKER="$(deploy_compute_limits_block "${APP_LIMIT_MEM_WORKER-}")"
  APP_PODMANARGS_LIMITS_FS="$(deploy_compute_limits_block "${APP_LIMIT_MEM_FS-}")"
  export APP_FS_VOLUME_MAX_GB="${APP_FS_VOLUME_MAX_GB:-100}"
  export APP_FS_VOLUME_MAX="${APP_FS_VOLUME_MAX_GB:-}"
  # Compute bind-mount options for DB/FS/state volumes when custom data paths are set
  export APP_DATA_VOLUME_OPTIONS_DB=""
  export APP_DATA_VOLUME_OPTIONS_FS=""
  export APP_DATA_VOLUME_OPTIONS_STATE=""
  local fs_data_path="${APP_FS_DATA_PATH:-${APP_DATA_PATH:-}}"
  # "system" places fs_data on the default named volume while db/state stay on APP_DATA_PATH.
  [[ "${fs_data_path}" == "system" ]] && fs_data_path=""
  if [[ -n "${APP_DATA_PATH:-}" ]]; then
    APP_DATA_VOLUME_OPTIONS_DB=$'Driver=local\nType=none\nDevice='"${APP_DATA_PATH:-}/db"$'\nOptions=bind'
    APP_DATA_VOLUME_OPTIONS_STATE=$'Driver=local\nType=none\nDevice='"${APP_DATA_PATH:-}/state"$'\nOptions=bind'
  fi
  if [[ -n "${fs_data_path}" ]]; then
    APP_DATA_VOLUME_OPTIONS_FS=$'Driver=local\nType=none\nDevice='"${fs_data_path}/fs"$'\nOptions=bind'
  fi
  deploy_prepare_proxy_tls_mounts
  deploy_render_template_file "${TPL_DIR}/network.network" "${APP_QUADLET_DIR:-}/network.network"
  deploy_render_template_file "${TPL_DIR}/db.volume" "${APP_QUADLET_DIR:-}/db.volume"
  deploy_render_template_file "${TPL_DIR}/fs.volume" "${APP_QUADLET_DIR:-}/fs.volume"
  deploy_render_template_file "${TPL_DIR}/state.volume" "${APP_QUADLET_DIR:-}/state.volume"
  deploy_render_template_file "${TPL_DIR}/state.container" "${APP_QUADLET_DIR:-}/state.container"
  deploy_render_template_file "${TPL_DIR}/fs.container" "${APP_QUADLET_DIR:-}/fs.container"
  deploy_render_template_file "${TPL_DIR}/db.container" "${APP_QUADLET_DIR:-}/db.container"
  deploy_render_template_file "${TPL_DIR}/be.container" "${APP_QUADLET_DIR:-}/be.container"
  deploy_render_template_file "${TPL_DIR}/worker.container" "${APP_QUADLET_DIR:-}/worker.container"
  deploy_render_template_file "${TPL_DIR}/fe.container" "${APP_QUADLET_DIR:-}/fe.container"
  deploy_render_template_file "${TPL_DIR}/reverse-proxy.container" "${APP_QUADLET_DIR:-}/reverse-proxy.container"
  if [[ "${APP_PGADMIN_ENABLED:-false}" == "true" ]]; then
    deploy_render_template_file "${TPL_DIR}/pgadmin.container" "${APP_QUADLET_DIR:-}/pgadmin.container"
    local pgadmin_tpl="${DEPLOY_KIT_DIR}/pgadmin/servers.json.template" pgadmin_out="${APP_STATE_DIR:-}/pgadmin/servers.json"
    if [[ -f "${pgadmin_tpl}" ]]; then
      local servers_content
      servers_content="$(cat "${pgadmin_tpl}")"
      servers_content="${servers_content//\{\{APP_ADMIN_DB_USERNAME\}\}/${APP_ADMIN_DB_USERNAME:-evidba}}"
      printf "%s\n" "${servers_content}" > "${pgadmin_out}"
      log "OK: rendered pgAdmin servers.json"
    fi
  else
    [[ -f "${APP_QUADLET_DIR:-}/pgadmin.container" ]] && rm "${APP_QUADLET_DIR:-}/pgadmin.container"
  fi
  # Rendered units and the secrets env carry credentials; keep them owner-only.
  chmod 600 "${APP_QUADLET_DIR:-}"/*.container 2>/dev/null || true
  if [[ -f "${DEPLOY_KIT_DIR}/config/app.secrets.env" ]]; then
    chmod 600 "${DEPLOY_KIT_DIR}/config/app.secrets.env" 2>/dev/null || true
  fi
  log "OK: rendered Quadlet files into ${APP_QUADLET_DIR:-}"
}

# deploy_is_system_locked_env_key reports whether $1 is one of the non-image
# constants owned by the deploy kit. Image refs are not in this set: their tags
# follow the installed release. Returns 0 for a locked key and 1 otherwise.
deploy_is_system_locked_env_key() {
  case "${1:-}" in
    APP_NETWORK|APP_NETWORK_SUBNET|APP_NETWORK_GATEWAY|APP_BE_PORT|APP_FE_PORT|APP_DB_PORT|APP_VALKEY_PORT|APP_VALKEY_SECRET_NAME|APP_FS_S3_PORT|APP_FS_BUCKET|APP_FS_SECRET_NAME|APP_ENCRYPTION_KEY_SECRET_NAME|APP_POSTGRES_DB|APP_POSTGRES_USER|APP_INSTALL_REPO)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

# deploy_sync_system_env_keys_from_template copies system-locked values from
# template onto matching keys in target when the two values differ. Keys the
# target does not define are left absent. User-configurable keys are not
# rewritten. Each changed line is written through a temp file and then cat
# back onto target so the target inode, mode, and owner stay unchanged.
# Returns 1 when either file is missing or a rewrite cannot be saved.
deploy_sync_system_env_keys_from_template() {
  local template="${1:-}"
  local target="${2:-}"
  [[ -f "$template" && -f "$target" ]] || return 1

  local line=""
  local key=""
  local tpl_val=""
  local cur_line=""
  local cur_val=""
  local tmp=""
  local cur=""

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || continue
    key="${line%%=*}"
    deploy_is_system_locked_env_key "$key" || continue
    grep -q "^${key}=" "$target" 2>/dev/null || continue
    tpl_val="${line#*=}"
    cur_line="$(grep "^${key}=" "$target" 2>/dev/null | tail -n 1)"
    cur_val="${cur_line#*=}"
    cur_val="${cur_val%$'\r'}"
    [[ "$cur_val" == "$tpl_val" ]] && continue
    tmp="$(mktemp)" || return 1
    while IFS= read -r cur || [[ -n "$cur" ]]; do
      if [[ "$cur" =~ ^${key}= ]]; then
        printf '%s\n' "${key}=${tpl_val}"
      else
        printf '%s\n' "$cur"
      fi
    done < "$target" > "$tmp"
    if ! cat "$tmp" > "$target"; then
      rm -f "$tmp"
      return 1
    fi
    rm -f "$tmp"
  done < "$template"
  return 0
}

# Rebuild target_env_file so template_file is the canonical line skeleton.
# Comment lines, blank lines, and section headers are copied from the template
# (trailing CR stripped). A KEY= line keeps the target file's last matching
# KEY= line when that key exists there; otherwise the template default is
# written and the key is appended to DEPLOY_RECONCILE_ADDED_KEYS. Keys present
# only in the target are omitted and recorded, sorted and unique, in
# DEPLOY_RECONCILE_REMOVED_KEYS. Both globals are newline-separated and have
# no leading or trailing blank line. Bash 3.2 safe: no associative arrays.
# Overwrites target_env_file in place so its mode and ownership stay unchanged.
deploy_reconcile_env_from_template() {
  local template_file="${1:-}"
  local target_env_file="${2:-}"
  [[ -f "$template_file" && -f "$target_env_file" ]] || return 1

  # Caller-visible globals. Intentionally not local.
  DEPLOY_RECONCILE_ADDED_KEYS=""
  DEPLOY_RECONCILE_REMOVED_KEYS=""

  local -a target_lines=()
  local line=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    target_lines+=("$line")
  done < "$target_env_file"

  local template_keys=$'\n'
  local key=""
  local target_line=""
  local found=0
  local i=0
  local tmp=""
  tmp="$(mktemp)" || return 1

  {
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      if [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
        key="${line%%=*}"
        template_keys="${template_keys}${key}"$'\n'
        target_line=""
        found=0
        for ((i=0; i<${#target_lines[@]}; i++)); do
          if [[ "${target_lines[i]}" == "${key}="* ]]; then
            target_line="${target_lines[i]}"
            found=1
          fi
        done
        if [[ "$found" -eq 1 ]]; then
          printf '%s\n' "$target_line"
        else
          printf '%s\n' "$line"
          if [[ -z "$DEPLOY_RECONCILE_ADDED_KEYS" ]]; then
            DEPLOY_RECONCILE_ADDED_KEYS="$key"
          else
            DEPLOY_RECONCILE_ADDED_KEYS="${DEPLOY_RECONCILE_ADDED_KEYS}"$'\n'"${key}"
          fi
        fi
      else
        printf '%s\n' "$line"
      fi
    done < "$template_file"
  } > "$tmp"

  local raw_keys=""
  local sorted_keys=""
  for ((i=0; i<${#target_lines[@]}; i++)); do
    line="${target_lines[i]}"
    if [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      key="${line%%=*}"
      raw_keys="${raw_keys}${key}"$'\n'
    fi
  done
  sorted_keys="$(printf '%s' "$raw_keys" | LC_ALL=C sort -u)"
  while IFS= read -r key || [[ -n "$key" ]]; do
    [[ -z "$key" ]] && continue
    case "$template_keys" in
      *$'\n'"${key}"$'\n'*) ;;
      *)
        if [[ -z "$DEPLOY_RECONCILE_REMOVED_KEYS" ]]; then
          DEPLOY_RECONCILE_REMOVED_KEYS="$key"
        else
          DEPLOY_RECONCILE_REMOVED_KEYS="${DEPLOY_RECONCILE_REMOVED_KEYS}"$'\n'"${key}"
        fi
        ;;
    esac
  done <<< "${sorted_keys}"

  if ! cat "${tmp}" > "${target_env_file}"; then
    rm -f "${tmp}"
    return 1
  fi
  rm -f "${tmp}"
  return 0
}
