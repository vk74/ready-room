#!/usr/bin/env bash
#
# Version: 0.29.27
# Purpose: Phase 4/5 of an application update: replace kits, merge env and secrets, update image tags, render templates, reload systemd, and refresh the disk monitor and internal PKI renewal timers. Takes APP_HOME as $1. Does not pull images.
# File: update-4-files-and-config.sh
#
# Changes in v0.29.27:
# - refresh_disk_monitor() also renders app-internal-pki-renew.service and app-internal-pki-renew.timer, makes scripts/tls/renew-internal-pki.sh executable, and enables app-internal-pki-renew.timer.
#
# Changes in v0.29.26:
# - ensure_internal_pki() runs after update_all_image_tags() and before rendering. It generates or renews the internal PKI in config/state/internal-pki with the new backend image and registers the internal_* Podman secrets.
#
# Changes in v0.29.24:
# - ensure_jwt_hs512_secret() runs after ensure_encryption_key_and_secret(). It generates jwt_secret.json when the file is absent or lacks current.kid / current.secret, then writes the Podman secret named by APP_JWT_SECRET_NAME (default jwt_secret).
# - When merge_secrets() retired the RS256 key settings and left APP_JWT_GENERATE_KEY disabled without APP_JWT_SECRET_FILE_PATH, APP_JWT_GENERATE_KEY is set to true.
#
# Changes in v0.29.21:
# - ensure_encryption_key_and_secret() generates a 64-hex KEK only when app.encryption_keys is empty, then writes Podman secret encryption_key. Existing keyring rows with an empty KEK fail closed.
# - encryption_keys_row_count checks to_regclass first and prints 0 when the table is absent, then counts app.encryption_keys rows only when the table exists, so a pre-0.29.21 database is not parsed against a missing relation.
#
# Changes in v0.28.14:
# - merge_env() syncs system-locked constants from env/app.template.env via deploy_sync_system_env_keys_from_template.
# - merge_secrets() reconciles config/app.secrets.env from app.secrets.template.env via deploy_reconcile_env_from_template and preserves mode 600.
#
# Changes in v0.28.11:
# - merge_env() reconciles config/app.env from env/app.template.env via deploy_reconcile_env_from_template, preserving values of active keys and removing retired or unknown keys.
# - load_env_and_render() removes all existing *.container, *.volume, *.network, and network files in APP_QUADLET_DIR before rendering templates.
#
# Changes in v0.28.9:
# - State memory log reports APP_LIMIT_MEM_STATE and the derived Valkey maxmemory.
#
# Changes in v0.27.2:
# - Sync APP_INSTALL_REPO in config/app.env from app.template.env during update_all_image_tags().
#
# Changes in v0.26.3:
# - Kit and configuration phase. update_all_image_tags appends each replaced image ref to replaced-infra-images.list for phase 5.
# - pull_images is retained and is not called. Phase 1 already verified or pulled every required image.
# - Scripts under the installed scripts directory are made executable recursively. Rendering sources scripts/lib/render-templates.sh, then scripts/render-templates.sh.
# - The disk monitor script is scripts/admin/check-disk-space.sh.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/update-common.sh
. "${SCRIPT_DIR}/lib/update-common.sh"
init_update_context "${1:?usage: update-4-files-and-config.sh <APP_HOME>}" "$SCRIPT_DIR"

# --- Replace deploy kit (runs AFTER a successful migration + schema-health) ---
replace_deploy_kit() {
  log_tee "replacing deploy kit..."

  local item
  for item in "${APP_HOME}"/* "${APP_HOME}"/.[!.]* "${APP_HOME}"/..?*; do
    [[ ! -e "$item" ]] && continue
    local basename
    basename=$(basename "$item")
    if [[ "$basename" == "config" ]] || [[ "$basename" == "update" ]]; then
      continue
    fi
    rm -rf "$item"
  done

  cp -a "${NEW_DEPLOY_DIR}/"* "${APP_HOME}/" 2>/dev/null || true
  for item in "${NEW_DEPLOY_DIR}"/.[!.]* "${NEW_DEPLOY_DIR}"/..?*; do
    [[ -e "$item" ]] && cp -a "$item" "${APP_HOME}/" 2>/dev/null || true
  done

  if [[ -f "${UPDATE_VERSION_DIR}/package.json" ]]; then
    cp -a "${UPDATE_VERSION_DIR}/package.json" "${APP_HOME}/package.json"
    log_tee " ${SYM_OK} package.json updated"
  fi

  chmod +x "${APP_HOME}/install.sh" 2>/dev/null || true
  if [[ -d "${APP_HOME}/scripts" ]]; then
    find "${APP_HOME}/scripts" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
  fi
  log_tee " ${SYM_OK} new deploy kit copied to ${APP_HOME}"
}

# --- Replace update kit ---
replace_update_kit() {
  log_tee "replacing update kit..."

  if [[ -d "${APP_HOME}/update" ]]; then
    rm -rf "${APP_HOME}/update"
  fi
  if [[ -d "$NEW_UPDATE_DIR" ]]; then
    cp -a "$NEW_UPDATE_DIR" "${APP_HOME}/update"
    if [[ -d "${APP_HOME}/update/scripts" ]]; then
      chmod +x "${APP_HOME}/update/scripts/"*.sh 2>/dev/null || true
    fi
    log_tee " ${SYM_OK} new update kit copied to ${APP_HOME}/update"
  else
    log_tee " ${SYM_WARN} no update kit in staging; skipping"
  fi
}

# --- Merge env (reconcile to the template skeleton, preserve configured values) ---
merge_env() {
  local template="${APP_HOME}/env/app.template.env"
  local target="${CONFIG_DIR}/app.env"
  local render_script=""
  local added=0
  local removed=0
  local key=""

  if [[ ! -f "$template" ]]; then
    log_tee " ${SYM_WARN} app.template.env not found at ${template}; skipping env merge"
    return
  fi
  if [[ ! -f "$target" ]]; then
    log_tee " ${SYM_WARN} app.env not found at ${target}; skipping env merge"
    return
  fi

  log_tee "merging environment variables..."

  if ! declare -F deploy_reconcile_env_from_template >/dev/null 2>&1; then
    render_script="${APP_HOME}/scripts/lib/render-templates.sh"
    if [[ ! -f "$render_script" ]]; then
      render_script="${APP_HOME}/scripts/render-templates.sh"
    fi
    if [[ ! -f "$render_script" ]]; then
      log_tee " ${SYM_FAIL} render-templates.sh not found under ${APP_HOME}/scripts"
      exit 1
    fi
    # shellcheck disable=SC1090
    source "$render_script"
  fi
  if ! declare -F deploy_reconcile_env_from_template >/dev/null 2>&1; then
    log_tee " ${SYM_FAIL} deploy_reconcile_env_from_template is not defined"
    exit 1
  fi
  if ! deploy_reconcile_env_from_template "$template" "$target"; then
    log_tee " ${SYM_FAIL} env merge failed for ${target}"
    exit 1
  fi
  if declare -F deploy_sync_system_env_keys_from_template >/dev/null 2>&1; then
    if ! deploy_sync_system_env_keys_from_template "$template" "$target"; then
      log_tee " ${SYM_FAIL} system env key sync failed for ${target}"
      exit 1
    fi
  fi

  if [[ -n "${DEPLOY_RECONCILE_ADDED_KEYS:-}" ]]; then
    while IFS= read -r key || [[ -n "$key" ]]; do
      [[ -z "$key" ]] && continue
      log_tee "   added: ${key}"
      added=$((added + 1))
    done <<< "${DEPLOY_RECONCILE_ADDED_KEYS}"
  fi

  if [[ -n "${DEPLOY_RECONCILE_REMOVED_KEYS:-}" ]]; then
    while IFS= read -r key || [[ -n "$key" ]]; do
      [[ -z "$key" ]] && continue
      log_tee "   removed obsolete key: ${key}"
      removed=$((removed + 1))
    done <<< "${DEPLOY_RECONCILE_REMOVED_KEYS}"
  fi

  if [[ "$added" -eq 0 && "$removed" -eq 0 ]]; then
    log_tee " ${SYM_OK} env merge: no new variables"
  elif [[ "$removed" -gt 0 ]]; then
    log_tee " ${SYM_OK} env merge: ${added} variable(s) added, ${removed} retired variable(s) removed"
  else
    log_tee " ${SYM_OK} env merge: ${added} variable(s) added"
  fi
}

# --- Merge secrets (reconcile to the template skeleton, preserve configured values) ---
merge_secrets() {
  local template=""
  if [[ -f "${APP_HOME}/env/app.secrets.template.env" ]]; then
    template="${APP_HOME}/env/app.secrets.template.env"
  elif [[ -f "${APP_HOME}/app.secrets.template.env" ]]; then
    template="${APP_HOME}/app.secrets.template.env"
  fi
  local target="${CONFIG_DIR}/app.secrets.env"
  local render_script=""
  local added=0
  local removed=0
  local key=""

  if [[ -z "$template" ]]; then
    log_tee " ${SYM_WARN} app.secrets.template.env not found; skipping secrets merge"
    return
  fi
  if [[ ! -f "$target" ]]; then
    log_tee " ${SYM_WARN} app.secrets.env not found at ${target}; skipping secrets merge"
    return
  fi

  log_tee "merging secrets..."

  if ! declare -F deploy_reconcile_env_from_template >/dev/null 2>&1; then
    render_script="${APP_HOME}/scripts/lib/render-templates.sh"
    if [[ ! -f "$render_script" ]]; then
      render_script="${APP_HOME}/scripts/render-templates.sh"
    fi
    if [[ ! -f "$render_script" ]]; then
      log_tee " ${SYM_FAIL} render-templates.sh not found under ${APP_HOME}/scripts"
      exit 1
    fi
    # shellcheck disable=SC1090
    source "$render_script"
  fi
  if ! declare -F deploy_reconcile_env_from_template >/dev/null 2>&1; then
    log_tee " ${SYM_FAIL} deploy_reconcile_env_from_template is not defined"
    exit 1
  fi
  if ! deploy_reconcile_env_from_template "$template" "$target"; then
    log_tee " ${SYM_FAIL} secrets merge failed for ${target}"
    exit 1
  fi
  chmod 600 "$target" 2>/dev/null || true

  if [[ -n "${DEPLOY_RECONCILE_ADDED_KEYS:-}" ]]; then
    while IFS= read -r key || [[ -n "$key" ]]; do
      [[ -z "$key" ]] && continue
      log_tee "   added: ${key}"
      added=$((added + 1))
    done <<< "${DEPLOY_RECONCILE_ADDED_KEYS}"
  fi

  if [[ -n "${DEPLOY_RECONCILE_REMOVED_KEYS:-}" ]]; then
    while IFS= read -r key || [[ -n "$key" ]]; do
      [[ -z "$key" ]] && continue
      log_tee "   removed obsolete key: ${key}"
      removed=$((removed + 1))
    done <<< "${DEPLOY_RECONCILE_REMOVED_KEYS}"
  fi

  if [[ "$added" -eq 0 && "$removed" -eq 0 ]]; then
    log_tee " ${SYM_OK} secrets merge: no new variables"
  elif [[ "$removed" -gt 0 ]]; then
    log_tee " ${SYM_OK} secrets merge: ${added} variable(s) added, ${removed} retired variable(s) removed"
  else
    log_tee " ${SYM_OK} secrets merge: ${added} variable(s) added"
  fi
}

# --- Read version from EVI_HOME/package.json ---
read_package_json_version() {
  local field="$1"
  local pkg="${APP_HOME}/package.json"
  if [[ ! -f "$pkg" ]]; then
    echo ""
    return
  fi
  grep -o "\"${field}\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" "$pkg" 2>/dev/null | \
    sed 's/.*:[[:space:]]*"\([^"]*\)".*/\1/' | head -1 || echo ""
}

# --- Update ALL image tags in config/app.env from package.json ---
update_all_image_tags() {
  local env_file="${CONFIG_DIR}/app.env"
  if [[ ! -f "$env_file" ]]; then
    log_tee " ${SYM_WARN} app.env not found, skipping image tag update"
    return
  fi
  local pkg="${APP_HOME}/package.json"
  if [[ ! -f "$pkg" ]]; then
    log_tee " ${SYM_WARN} package.json not found, skipping image tag update"
    return
  fi

  log_tee "updating container image tags in app.env..."
  : > "$REPLACED_INFRA_FILE"

  # Internal images: tag from package.json. Repository comes from app.template.env
  # when that line is set, so a non-canonical registry is reset and queued for prune.
  local ver
  ver=$(read_package_json_version "version")
  if [[ -n "$ver" ]]; then
    local env_key base_ref current_line current_val current_repo tpl_line tpl_val
    local template="${APP_HOME}/env/app.template.env"
    for env_key in APP_FE_IMAGE APP_BE_IMAGE APP_DB_IMAGE APP_WORKER_IMAGE; do
      current_line=$(grep "^${env_key}=" "$env_file" 2>/dev/null | head -1) || true
      [[ -z "$current_line" ]] && continue
      current_val="${current_line#*=}"
      current_val=$(echo "$current_val" | tr -d '"' | tr -d "'")
      tpl_val=""
      if [[ -f "$template" ]]; then
        tpl_line=$(grep "^${env_key}=" "$template" 2>/dev/null | head -1) || true
        tpl_val="${tpl_line#*=}"
        tpl_val=$(echo "$tpl_val" | tr -d '"' | tr -d "'")
      fi
      if [[ -n "$tpl_val" ]]; then
        base_ref="${tpl_val%:*}"
      else
        base_ref="${current_val%:*}"
      fi
      current_repo="${current_val%:*}"
      if [[ -n "$current_val" && "$current_repo" != "$base_ref" ]]; then
        log_tee " ${SYM_WARN} ${env_key} repository ${current_repo} differs from canonical ${base_ref}; resetting to ${base_ref}:${ver}"
        REPLACED_INFRA_IMAGES+=("$current_val")
        printf '%s\n' "$current_val" >> "$REPLACED_INFRA_FILE"
      fi
      sed -i "s|^${env_key}=.*|${env_key}=${base_ref}:${ver}|" "$env_file"
      log_tee "   ${env_key}=${base_ref}:${ver}"
    done
  fi

  # External images: replace with full ref from package.json.infrastructure
  local infra_map=(
    "reverse-proxy:APP_PROXY_IMAGE"
    "state:APP_STATE_IMAGE"
    "fs:APP_FS_IMAGE"
    "pgadmin:APP_PGADMIN_IMAGE"
  )
  local entry infra_key env_key new_ref
  for entry in "${infra_map[@]}"; do
    infra_key="${entry%%:*}"
    env_key="${entry##*:}"
    new_ref=$(read_json_field_from_file "$pkg" "$infra_key")
    [[ -z "$new_ref" ]] && continue
    if grep -q "^${env_key}=" "$env_file" 2>/dev/null; then
      local old_line old_ref
      old_line=$(grep "^${env_key}=" "$env_file" 2>/dev/null | head -1) || true
      old_ref="${old_line#*=}"
      old_ref=$(echo "$old_ref" | tr -d '"' | tr -d "'")
      if [[ -n "$old_ref" && "$old_ref" != "$new_ref" ]]; then
        REPLACED_INFRA_IMAGES+=("$old_ref")
        printf '%s\n' "$old_ref" >> "$REPLACED_INFRA_FILE"
      fi
      sed -i "s|^${env_key}=.*|${env_key}=${new_ref}|" "$env_file"
      log_tee "   ${env_key}=${new_ref}"
    fi
  done

  # Distribution repository: keep config/app.env aligned with app.template.env.
  local tpl_install_repo=""
  local install_tpl="${APP_HOME}/env/app.template.env"
  if [[ -f "$install_tpl" ]]; then
    local tpl_install_line
    tpl_install_line=$(grep "^APP_INSTALL_REPO=" "$install_tpl" 2>/dev/null | head -1) || true
    tpl_install_repo="${tpl_install_line#*=}"
    tpl_install_repo=$(echo "$tpl_install_repo" | tr -d '"' | tr -d "'")
  fi
  if [[ -n "$tpl_install_repo" ]] && grep -q "^APP_INSTALL_REPO=" "$env_file" 2>/dev/null; then
    sed -i "s|^APP_INSTALL_REPO=.*|APP_INSTALL_REPO=${tpl_install_repo}|" "$env_file"
    log_tee "   APP_INSTALL_REPO=${tpl_install_repo}"
  fi

  log_tee " ${SYM_OK} image tags updated"
}

# is_hex_kek returns 0 when $1 is exactly 64 hex characters.
is_hex_kek() {
  [[ "${1:-}" =~ ^[0-9a-fA-F]{64}$ ]]
}

# generate_encryption_kek prints a 64-character hex master key.
generate_encryption_kek() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32
    return 0
  fi
  if command -v xxd >/dev/null 2>&1; then
    xxd -p -l 32 /dev/urandom | tr -d '\n'
    printf '\n'
    return 0
  fi
  od -An -N32 -tx1 /dev/urandom | tr -d ' \n'
  printf '\n'
}

# upsert_secret_key writes KEY=value into config/app.secrets.env.
upsert_secret_key() {
  local key="$1" val="$2"
  local target="${CONFIG_DIR}/app.secrets.env"
  if grep -q "^${key}=" "$target" 2>/dev/null; then
    sed -i "s|^${key}=.*|${key}=${val}|" "$target"
  else
    printf '%s=%s\n' "${key}" "${val}" >> "$target"
  fi
  chmod 600 "$target" 2>/dev/null || true
}

# encryption_keys_row_count prints the app.encryption_keys row count, or 0 when the table is absent.
# Existence is queried separately because PostgreSQL resolves FROM app.encryption_keys at parse time.
encryption_keys_row_count() {
  local db_name="${1:-maindb}"
  local exists=""
  local count=""
  if ! podman container inspect db --format '{{.State.Running}}' 2>/dev/null | grep -q "true"; then
    printf '0\n'
    return 0
  fi
  exists="$(podman exec db psql -U postgres -d "${db_name}" -tAc "SELECT CASE WHEN to_regclass('app.encryption_keys') IS NULL THEN 0 ELSE 1 END" 2>/dev/null || echo "0")"
  exists="$(printf '%s' "${exists}" | tr -d '[:space:]')"
  if [[ "${exists}" != "1" ]]; then
    printf '0\n'
    return 0
  fi
  count="$(podman exec db psql -U postgres -d "${db_name}" -tAc "SELECT COUNT(*) FROM app.encryption_keys" 2>/dev/null || echo "0")"
  count="$(printf '%s' "${count}" | tr -d '[:space:]')"
  if [[ "${count}" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "${count}"
  else
    printf '0\n'
  fi
}

# ensure_encryption_key_and_secret generates a KEK only for an empty keyring, then updates the Podman secret.
ensure_encryption_key_and_secret() {
  local env_file="${CONFIG_DIR}/app.env"
  local secrets_file="${CONFIG_DIR}/app.secrets.env"
  local db_name="maindb"
  local secret_name="encryption_key"
  local kek=""
  local prev=""
  local row_count="0"
  local tmp_file=""

  log_tee "ensuring master encryption key and podman secret..."

  if [[ ! -f "$secrets_file" ]]; then
    log_tee " ${SYM_FAIL} app.secrets.env not found at ${secrets_file}"
    exit 1
  fi

  set +u
  if [[ -f "$env_file" ]]; then
    # shellcheck disable=SC1090
    source "$env_file"
  fi
  # shellcheck disable=SC1090
  source "$secrets_file"
  set -u

  db_name="${APP_POSTGRES_DB:-maindb}"
  secret_name="${APP_ENCRYPTION_KEY_SECRET_NAME:-encryption_key}"
  kek="${APP_ENCRYPTION_KEY:-}"
  prev="${APP_ENCRYPTION_KEY_PREVIOUS:-}"

  if [[ -z "${kek}" ]]; then
    row_count="$(encryption_keys_row_count "${db_name}")"
    if [[ "${row_count}" -gt 0 ]]; then
      log_tee " ${SYM_FAIL} APP_ENCRYPTION_KEY is empty, but app.encryption_keys already has ${row_count} row(s). Refusing to generate a new master key."
      exit 1
    fi
    kek="$(generate_encryption_kek)"
    kek="$(printf '%s' "${kek}" | tr -d '[:space:]')"
    upsert_secret_key "APP_ENCRYPTION_KEY" "${kek}"
    APP_ENCRYPTION_KEY="${kek}"
    log_tee " ${SYM_OK} generated APP_ENCRYPTION_KEY"
  fi

  if ! is_hex_kek "${kek}"; then
    log_tee " ${SYM_FAIL} APP_ENCRYPTION_KEY must be 64 hexadecimal characters"
    exit 1
  fi
  if [[ -n "${prev}" ]] && ! is_hex_kek "${prev}"; then
    log_tee " ${SYM_FAIL} APP_ENCRYPTION_KEY_PREVIOUS must be empty or 64 hexadecimal characters"
    exit 1
  fi

  tmp_file="$(mktemp)"
  chmod 600 "${tmp_file}"
  {
    printf 'KEY=%s\n' "${kek}"
    if [[ -n "${prev}" ]]; then
      printf 'PREV=%s\n' "${prev}"
    fi
  } > "${tmp_file}"
  if podman secret inspect "${secret_name}" >/dev/null 2>&1; then
    podman secret rm "${secret_name}" >/dev/null || true
  fi
  if ! podman secret create "${secret_name}" "${tmp_file}" >/dev/null; then
    rm -f "${tmp_file}"
    log_tee " ${SYM_FAIL} failed to create podman secret ${secret_name}"
    exit 1
  fi
  rm -f "${tmp_file}"
  log_tee " ${SYM_OK} podman secret ${secret_name} updated"
}

# jwt_hs512_secret_valid returns 0 when $1 is one JSON object with non-empty
# string values at .current.kid and .current.secret.
jwt_hs512_secret_valid() {
  local file="$1"
  [[ -f "${file}" ]] || return 1
  jq -se '
    length == 1 and (.[0] | type == "object" and (.current | type == "object")
      and (.current.kid | type == "string" and length > 0)
      and (.current.secret | type == "string" and length > 0))
  ' "${file}" >/dev/null 2>&1
}

# ensure_jwt_hs512_secret keeps a valid HS512 keyring or generates a new one,
# then creates or updates the Podman secret mounted into the backend.
ensure_jwt_hs512_secret() {
  local env_file="${CONFIG_DIR}/app.env"
  local secrets_file="${CONFIG_DIR}/app.secrets.env"
  local generator="${APP_HOME}/scripts/tls/gen-jwt-hs512-secret.sh"
  local state_dir=""
  local secret_file=""
  local secret_name=""

  log_tee "ensuring JWT HS512 keyring and podman secret..."

  if [[ ! -f "$secrets_file" ]]; then
    log_tee " ${SYM_FAIL} app.secrets.env not found at ${secrets_file}"
    exit 1
  fi
  if ! command -v jq >/dev/null 2>&1; then
    log_tee " ${SYM_FAIL} jq is required to check the JWT keyring"
    exit 1
  fi

  set +u
  if [[ -f "$env_file" ]]; then
    # shellcheck disable=SC1090
    source "$env_file"
  fi
  # shellcheck disable=SC1090
  source "$secrets_file"
  set -u

  state_dir="${APP_STATE_DIR:-${CONFIG_DIR}/state}"
  secret_file="${state_dir}/secrets/jwt_secret.json"
  secret_name="${APP_JWT_SECRET_NAME:-jwt_secret}"

  if jwt_hs512_secret_valid "${secret_file}"; then
    log_tee " ${SYM_OK} keeping existing JWT keyring"
  else
    if [[ -f "${secret_file}" ]]; then
      log_tee " ${SYM_WARN} ${secret_file} is not a valid JWT keyring; generating a new one"
    fi
    if [[ ! -f "${generator}" ]]; then
      log_tee " ${SYM_FAIL} ${generator} not found"
      exit 1
    fi
    if ! bash "${generator}" "${state_dir}/secrets" "jwt_secret.json" >/dev/null; then
      log_tee " ${SYM_FAIL} failed to generate ${secret_file}"
      exit 1
    fi
    log_tee " ${SYM_OK} generated JWT keyring"
  fi
  if ! chmod 600 "${secret_file}"; then
    log_tee " ${SYM_FAIL} failed to set mode 600 on ${secret_file}"
    exit 1
  fi

  # merge_secrets drops the retired RS256 key settings but keeps APP_JWT_GENERATE_KEY=false.
  # Without a keyring path, install.sh would refuse the next apply and restart.
  if [[ "${APP_JWT_GENERATE_KEY:-}" != "true" && -z "${APP_JWT_SECRET_FILE_PATH:-}" ]]; then
    upsert_secret_key "APP_JWT_GENERATE_KEY" "true"
    APP_JWT_GENERATE_KEY="true"
    log_tee " ${SYM_OK} set APP_JWT_GENERATE_KEY=true"
  fi

  if podman secret inspect "${secret_name}" >/dev/null 2>&1; then
    podman secret rm "${secret_name}" >/dev/null || true
  fi
  if ! podman secret create "${secret_name}" "${secret_file}" >/dev/null; then
    log_tee " ${SYM_FAIL} failed to create podman secret ${secret_name}"
    exit 1
  fi
  log_tee " ${SYM_OK} podman secret ${secret_name} updated"
}

# ensure_internal_pki generates or renews the internal PKI and registers its
# Podman secrets. It must run after update_all_image_tags: only the new backend
# image supports --gen-internal-pki. Phase 1 already pulled that image.
ensure_internal_pki() {
  local env_file="${CONFIG_DIR}/app.env"
  local generator="${APP_HOME}/scripts/tls/gen-internal-pki.sh"
  local state_dir="${APP_STATE_DIR:-${CONFIG_DIR}/state}"
  local image=""
  local output=""

  log_tee "ensuring internal PKI and podman secrets..."

  if [[ -f "$env_file" ]]; then
    image="$(grep '^APP_BE_IMAGE=' "$env_file" 2>/dev/null | tail -n 1 | cut -d= -f2- | tr -d "\"'\r" || true)"
  fi
  if [[ -z "${image}" ]]; then
    log_tee " ${SYM_FAIL} APP_BE_IMAGE is not set in ${env_file}"
    exit 1
  fi
  if [[ ! -f "${generator}" ]]; then
    log_tee " ${SYM_FAIL} ${generator} not found"
    exit 1
  fi
  if ! output="$(bash "${generator}" "${state_dir}/internal-pki" "${image}" 2>&1)"; then
    log_tee " ${SYM_FAIL} failed to prepare internal PKI: ${output}"
    exit 1
  fi
  log_tee " ${SYM_OK} ${output#OK: }"
}

# --- Load env+secrets, source render-templates.sh, render quadlets and configs ---
load_env_and_render() {
  log_tee "loading environment and rendering templates..."

  local env_file="${CONFIG_DIR}/app.env"
  local secrets_file="${CONFIG_DIR}/app.secrets.env"

  if [[ ! -f "$env_file" ]]; then
    log_tee " ${SYM_FAIL} app.env not found at ${env_file}"
    return 1
  fi

  # Source env + secrets (secrets needed for quadlet templates with {{APP_POSTGRES_PASSWORD}} etc.)
  set +u
  # shellcheck disable=SC1090
  source "$env_file"
  if [[ -f "$secrets_file" ]]; then
    # shellcheck disable=SC1090
    source "$secrets_file"
  fi
  set -u
  # File/env token wins when the secrets key is empty so the worker quadlet gets a real value.
  load_github_token

  # Defaults for image/bucket/port/etc. come from the kit template so they
  # cannot drift from deploy-kit/env/app.template.env. Only unset keys are filled.
  local template="${APP_HOME}/env/app.template.env"
  if [[ -f "$template" ]]; then
    apply_template_defaults_for_unset "$template"
  else
    log_tee " ${SYM_WARN} app.template.env not found at ${template}; template defaults skipped"
  fi

  # Host-path values cannot live in the template (they depend on this machine).
  export APP_STATE_DIR="${APP_STATE_DIR:-${CONFIG_DIR}/state}"
  export APP_QUADLET_DIR="${APP_QUADLET_DIR:-${HOME}/.config/containers/systemd}"
  # Secret-name defaults live in app.secrets.template.env, not app.template.env.
  export APP_JWT_SECRET_NAME="${APP_JWT_SECRET_NAME:-jwt_secret}"
  export APP_ENCRYPTION_KEY_SECRET_NAME="${APP_ENCRYPTION_KEY_SECRET_NAME:-encryption_key}"
  export APP_ADMIN_DB_USERNAME="${APP_ADMIN_DB_USERNAME:-evidba}"
  # Empty APP_FS_DATA_PATH in the template means "fall back to APP_DATA_PATH".
  export APP_FS_DATA_PATH="${APP_FS_DATA_PATH:-${APP_DATA_PATH:-}}"
  # Derived alias — the template stores APP_FS_VOLUME_MAX_GB, not this name.
  export APP_FS_VOLUME_MAX="${APP_FS_VOLUME_MAX_GB:-}"

  # Ensure data directories exist when external DB/FS paths are set
  local fs_data_path="${APP_FS_DATA_PATH:-${APP_DATA_PATH:-}}"
  if [[ -n "${APP_DATA_PATH:-}" ]]; then
    mkdir -p "${APP_DATA_PATH:-}/db" 2>/dev/null || true
    mkdir -p "${APP_DATA_PATH:-}/state" 2>/dev/null || true
  fi
  if [[ -n "${fs_data_path}" ]]; then
    mkdir -p "${fs_data_path}/fs" 2>/dev/null || true
  fi
  if [[ -n "${APP_DATA_PATH:-}" ]] || [[ -n "${fs_data_path}" ]]; then
    log_tee " ${SYM_OK} ensured data directories (db: ${APP_DATA_PATH:-default}, fs: ${fs_data_path:-default})"
  fi

  # Set path variables for render-templates.sh contract
  TPL_DIR="${APP_HOME}/quadlet-templates"
  PROXY_DIR="${APP_HOME}/reverse-proxy"
  DEPLOY_KIT_DIR="${APP_HOME}"
  TLS_DIR="${CONFIG_DIR}/tls"

  # Source shared render functions. lib/ is the current layout; the flat
  # script remains for a kit that has not been rearranged yet.
  local render_script="${APP_HOME}/scripts/lib/render-templates.sh"
  if [[ ! -f "$render_script" ]]; then
    render_script="${APP_HOME}/scripts/render-templates.sh"
  fi
  if [[ ! -f "$render_script" ]]; then
    log_tee " ${SYM_FAIL} render-templates.sh not found under ${APP_HOME}/scripts"
    return 1
  fi
  # shellcheck disable=SC1090
  source "$render_script"
  render_validate_paths || {
    log_tee " ${SYM_FAIL} render path validation failed"
    return 1
  }

  if [[ -n "${APP_DATA_PATH:-}" ]]; then
    mkdir -p "${APP_DATA_PATH:-}/state" 2>/dev/null || true
  fi
  deploy_check_host_mem || {
    log_tee " ${SYM_FAIL} host ram < 2gb (minimum 2gb). deployment stopped."
    return 1
  }
  deploy_apply_state_memory_profile || true
  deploy_persist_limit_mem_state "${CONFIG_DIR}/app.env"
  deploy_warn_state_disk_if_needed
  deploy_render_valkey_conf "${APP_HOME}/state/valkey.conf" "${APP_STATE_DIR:-}/valkey/valkey.conf"
  local st_limit="${APP_LIMIT_MEM_STATE:-}"
  local st_maxmem
  st_maxmem="$(deploy_state_maxmemory_for_limit "${st_limit}")"
  log_tee " ${SYM_OK} state memory limit APP_LIMIT_MEM_STATE=${st_limit} → maxmemory ${st_maxmem}"

  # Clean existing quadlet files
  log_tee "   removing old quadlet files..."
  rm -f "${APP_QUADLET_DIR:-}"/*.container "${APP_QUADLET_DIR:-}"/*.volume "${APP_QUADLET_DIR:-}"/*.network "${APP_QUADLET_DIR:-}"/network 2>/dev/null || true

  # Render all quadlets from templates
  deploy_render_quadlets
  log_tee " ${SYM_OK} quadlets rendered"

  # Render Caddyfile
  deploy_render_caddyfile
  log_tee " ${SYM_OK} Caddyfile rendered"
}

# --- daemon-reload ---
daemon_reload() {
  log_tee "reloading systemd user daemon..."
  systemctl --user daemon-reload 2>/dev/null || true
  log_tee " ${SYM_OK} daemon-reload completed"
}

# --- Pull container images ---
# Not called from main. ensure_images_present (phase 1) already verified or
# pulled every required image before services stop, so phase 4 does not pull.
pull_images() {
  log_tee "pulling container images..."
  local env_file="${CONFIG_DIR}/app.env"
  if [[ ! -f "$env_file" ]]; then
    log_tee " ${SYM_WARN} app.env not found, skipping image pull"
    return
  fi
  set +u
  # shellcheck disable=SC1090
  source "$env_file"
  set -u

  local images=()
  local var img
  for var in "${APP_PULL_IMAGE_VARS[@]}"; do
    eval "img=\${${var}:-}"
    [[ -n "$img" ]] && images+=("$img")
  done

  if [[ ${#images[@]} -eq 0 ]]; then
    log_tee " ${SYM_WARN} no container images defined in app.env"
    return
  fi
  local img
  for img in "${images[@]}"; do
    log_tee "   pulling ${img}..."
    if podman_pull_ghcr "$img" 2>&1 | tail -1; then
      log_tee " ${SYM_OK} pulled ${img}"
    else
      log_tee " ${SYM_WARN} failed to pull ${img} (will use existing if available)"
    fi
  done

  # pgAdmin (conditional)
  if [[ "${APP_PGADMIN_ENABLED:-false}" == "true" ]] && [[ -n "${APP_PGADMIN_IMAGE:-}" ]]; then
    log_tee "   pulling ${APP_PGADMIN_IMAGE:-}..."
    if podman_pull_ghcr "${APP_PGADMIN_IMAGE:-}" 2>&1 | tail -1; then
      log_tee " ${SYM_OK} pulled ${APP_PGADMIN_IMAGE:-}"
    else
      log_tee " ${SYM_WARN} failed to pull ${APP_PGADMIN_IMAGE:-}"
    fi
  fi
}

# Install or refresh the disk-monitor and app-internal-pki-renew user units from the kit templates.
refresh_disk_monitor() {
  local _dm_tpl_dir="${APP_HOME}/systemd-templates"
  local _dm_user_dir="${HOME}/.config/systemd/user"
  if [[ -d "${_dm_tpl_dir}" ]]; then
    mkdir -p "${_dm_user_dir}"
    local _dm_unit _dm_content
    for _dm_unit in disk-monitor.service disk-monitor.timer app-internal-pki-renew.service app-internal-pki-renew.timer; do
      if [[ -f "${_dm_tpl_dir}/${_dm_unit}" ]]; then
        _dm_content="$(cat "${_dm_tpl_dir}/${_dm_unit}")"
        _dm_content="${_dm_content//\{\{DEPLOYMENT_DIR\}\}/${APP_HOME}}"
        printf "%s\n" "${_dm_content}" > "${_dm_user_dir}/${_dm_unit}"
      fi
    done
    chmod +x "${APP_HOME}/scripts/admin/check-disk-space.sh" 2>/dev/null || true
    chmod +x "${APP_HOME}/scripts/tls/renew-internal-pki.sh" 2>/dev/null || true
    systemctl --user daemon-reload 2>/dev/null || true
    systemctl --user enable --now disk-monitor.timer 2>/dev/null || true
    log_tee " ${SYM_OK} disk monitor timer installed"
    if systemctl --user enable --now app-internal-pki-renew.timer 2>/dev/null; then
      log_tee " ${SYM_OK} internal PKI renewal timer installed"
    else
      log_tee " ${SYM_WARN} could not enable app-internal-pki-renew.timer; internal certificates will not renew automatically"
    fi
  fi
}

# Errexit is off for the run sequence, matching the previous apply-update.sh main.
# Fatal steps exit explicitly so a best-effort command cannot abort the phase.
set +e

replace_deploy_kit
replace_update_kit
merge_env
merge_secrets
ensure_encryption_key_and_secret
ensure_jwt_hs512_secret
update_all_image_tags
ensure_internal_pki
load_env_and_render || exit 1
daemon_reload
refresh_disk_monitor
exit 0
