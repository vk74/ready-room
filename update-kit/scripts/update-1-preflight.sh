#!/usr/bin/env bash
#
# Version: 0.28.16
# Purpose: Phase 1/5 of an application update: validate paths, minVersion, staged agreement acceptance, instance state, sudo.pass, and local container images. Takes APP_HOME as $1.
# File: update-1-preflight.sh
#
# Changes in v0.28.16:
# - check_staged_agreements runs after the minVersion check and before any service stop. A staged agreements manifest that is already satisfied is skipped. One that is not must match accepted-agreements.json or the CLI accept flags, or the update stops and sudo.pass is removed.
#
# Changes in v0.28.14:
# - Bases 0.28.14 and 0.28.15 do not refuse the update when registration or Service Agreement acceptance is missing.
#
# Changes in v0.28.13:
# - validate_inputs refuses the update and removes sudo.pass when check_instance_updates_allowed fails.
#
# Changes in v0.28.5:
# - verify_instance_state runs after the minVersion check and before image pulls.
# - A blocking precheck, or warnings that were not acknowledged, aborts before
#   services stop and removes sudo.pass.
# - An ack-warnings flag whose contents are this version directory name, or the
#   literal true, is consumed and passed through as --allow-warnings.
#
# Changes in v0.26.3:
# - Pre-flight phase. sudo.pass is validated and left on disk for phase 2.
#   An invalid password is deleted and this script exits 1.
# - Missing release images are pulled here, before any service stop, with up to 3 attempts.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/update-common.sh
. "${SCRIPT_DIR}/lib/update-common.sh"
init_update_context "${1:?usage: update-1-preflight.sh <APP_HOME>}" "$SCRIPT_DIR"

# --- Step 1: Validate inputs ---
validate_inputs() {
  log_tee "validating update paths..."

  if [[ -z "$APP_HOME" ]]; then
    log_tee " ${SYM_FAIL} APP_HOME is empty"
    exit 1
  fi
  if [[ "$APP_HOME" == "/" ]] || [[ "$APP_HOME" == "$HOME" ]]; then
    log_tee " ${SYM_FAIL} safety check failed: APP_HOME must not be / or \$HOME"
    exit 1
  fi
  if [[ ! -d "$NEW_DEPLOY_DIR" ]]; then
    log_tee " ${SYM_FAIL} new deploy kit not found at ${NEW_DEPLOY_DIR}"
    exit 1
  fi
  if [[ ! -f "${NEW_DEPLOY_DIR}/install.sh" ]]; then
    log_tee " ${SYM_FAIL} new deploy kit is missing install.sh"
    exit 1
  fi
  if [[ ! -d "$NEW_UPDATE_DIR" ]]; then
    log_tee " ${SYM_FAIL} new update kit not found at ${NEW_UPDATE_DIR}"
    exit 1
  fi
  if [[ ! -d "${APP_HOME}/config" ]]; then
    log_tee " ${SYM_FAIL} application home directory structure invalid (config/ not found at ${APP_HOME}/config)"
    exit 1
  fi

  log_tee " ${SYM_OK} paths validated"
  log_tee "   application home:       ${APP_HOME}"
  log_tee "   New deploy kit: ${NEW_DEPLOY_DIR}"
  log_tee "   New update kit: ${NEW_UPDATE_DIR}"
  log_tee "   Config dir:     ${CONFIG_DIR}"

  if ! check_instance_updates_allowed "$APP_HOME"; then
    log_tee " ${SYM_FAIL} updates are disabled: complete instance registration and accept the Service Agreement in Application Settings -> System -> System and updates"
    rm -f "${UPDATES_DIR}/sudo.pass" || true
    exit 1
  fi
}

# --- Step 2: Check current version >= minVersion from new kit (staging package.json) ---
check_compatibility() {
  log_tee "checking version compatibility..."

  local current_version
  current_version=$(read_json_field_from_file "${APP_HOME}/package.json" "version")
  if [[ -z "$current_version" ]] || [[ "$current_version" == "unknown" ]]; then
    log_tee " ${SYM_WARN} could not read current version; proceeding anyway"
    return 0
  fi

  local new_pkg="${UPDATE_VERSION_DIR}/package.json"
  local min_version
  min_version=$(read_json_field_from_file "$new_pkg" "minVersion")
  if [[ -z "$min_version" ]]; then
    min_version=$(grep -o '"minVersion"[[:space:]]*:[[:space:]]*"[^"]*"' "$new_pkg" 2>/dev/null | sed 's/.*"minVersion"[[:space:]]*:[[:space:]]*"//' | sed 's/"$//' | head -1 || echo "")
  fi
  if [[ -z "$min_version" ]]; then
    log_tee " ${SYM_OK} no minVersion in new kit; compatibility check skipped"
    return 0
  fi

  local compat_result=0
  compare_versions "$current_version" "$min_version" || compat_result=$?
  if [[ $compat_result -eq 2 ]]; then
    log_tee " ${SYM_FAIL} incompatible: current version ${current_version} is older than minimum required ${min_version}"
    log_tee "   Please update to at least v${min_version} first."
    exit 1
  fi
  log_tee " ${SYM_OK} compatible (current ${current_version}, min required ${min_version})"
}

# --- Step 2b: Verify instance against reference baseline and dry-run config/render ---
verify_instance_state() {
  local verifier="${SCRIPT_DIR}/verify-instance.sh"
  if [[ ! -f "$verifier" ]]; then
    log_tee " ${SYM_WARN} verify-instance.sh not found at ${verifier}; skipping instance precheck"
    return 0
  fi
  chmod +x "$verifier" 2>/dev/null || true

  local ack_file="${UPDATES_DIR}/ack-warnings.flag"
  local -a verify_args=("$APP_HOME" --staged-dir "$UPDATE_VERSION_DIR" --report-file "${UPDATES_DIR}/precheck-report.json")
  if [[ -f "$ack_file" ]]; then
    local ack_ver=""
    ack_ver=$(cat "$ack_file" 2>/dev/null | tr -d '[:space:]' || true)
    rm -f "$ack_file" 2>/dev/null || true
    if [[ "$ack_ver" == "$VERSION_DIR_NAME" || "$ack_ver" == "true" ]]; then
      log_tee " ${SYM_WARN} pre-update warnings acknowledged by administrator; proceeding with --allow-warnings"
      verify_args+=(--allow-warnings)
    fi
  fi

  log_tee "verifying instance state and configuration..."
  local verify_out="" verify_rc=0
  verify_out=$("$verifier" "${verify_args[@]}" 2>&1) || verify_rc=$?
  if [[ -n "$verify_out" ]]; then
    printf '%s\n' "$verify_out" | while IFS= read -r line; do
      log_tee "   [precheck] $line"
    done
  fi
  if [[ $verify_rc -eq 1 ]]; then
    log_tee " ${SYM_FAIL} pre-update check failed with blocking issues; aborting before service stop"
    rm -f "${UPDATES_DIR}/sudo.pass" 2>/dev/null || true
    exit 1
  elif [[ $verify_rc -ne 0 ]]; then
    log_tee " ${SYM_FAIL} pre-update check reported unacknowledged warnings (exit ${verify_rc}); aborting before service stop"
    rm -f "${UPDATES_DIR}/sudo.pass" 2>/dev/null || true
    exit 1
  fi
  log_tee " ${SYM_OK} instance state and configuration verified"
}

# Read sudo.pass written by the Cockpit UI. An older panel can create the file
# a few hundred milliseconds after start-update launches this script, so wait
# up to 2 seconds. Leave the file for update-2-host-and-cockpit.sh. An invalid
# password is deleted here and this phase exits 1.
validate_sudo_password() {
  local pass_file="${UPDATES_DIR}/sudo.pass"
  local attempt=0
  while [[ ! -f "$pass_file" && "$attempt" -lt 4 ]]; do
    sleep 0.5
    attempt=$((attempt + 1))
  done
  if [[ ! -f "$pass_file" ]]; then
    return 0
  fi
  local password=""
  password=$(cat "$pass_file")
  if ! echo "$password" | sudo -S true 2>/dev/null; then
    log_tee " ${SYM_FAIL} sudo password validation failed"
    rm -f "$pass_file"
    exit 1
  fi
  log_tee " ${SYM_OK} sudo credentials verified"
}

# Resolve the new release's images from staging package.json and the staged
# template (same set the download flow already pulled). Pull any that are
# missing before services are stopped. Failure aborts the update.
ensure_images_present() {
  log_tee "verifying container images are present locally..."
  if ! resolve_expected_images; then
    exit 1
  fi
  local img=""
  local -a imgs=()
  if [[ ${#EXPECTED_IMAGES[@]} -gt 0 ]]; then
    imgs=("${EXPECTED_IMAGES[@]}")
  fi

  local -a missing=()
  for img in "${imgs[@]}"; do
    if ! podman image exists "$img" >/dev/null 2>&1; then
      missing+=("$img")
    fi
  done

  if [[ ${#missing[@]} -eq 0 ]]; then
    log_tee " ${SYM_OK} all ${#imgs[@]} container images verified in local storage"
    return 0
  fi

  local MAX_PULL_ATTEMPTS=3
  local attempt=1 backoff=0 pull_rc=1 pull_err=""
  for img in "${missing[@]}"; do
    pull_rc=1
    pull_err=""
    attempt=1
    while [[ "$attempt" -le "$MAX_PULL_ATTEMPTS" ]]; do
      log_tee "   pulling ${img} (attempt ${attempt}/${MAX_PULL_ATTEMPTS})..."
      pull_rc=0
      pull_err=$(podman_pull_ghcr "$img" 2>&1) || pull_rc=$?
      if [[ "$pull_rc" -eq 0 ]]; then
        log_tee " ${SYM_OK} pulled ${img}"
        break
      fi
      if [[ "$attempt" -lt "$MAX_PULL_ATTEMPTS" ]]; then
        if [[ "$attempt" -le 1 ]]; then
          backoff=3
        else
          backoff=6
        fi
        log_tee " ${SYM_WARN} pull failed for ${img} (attempt ${attempt}/${MAX_PULL_ATTEMPTS}); retrying in ${backoff}s..."
        sleep "$backoff"
      fi
      attempt=$((attempt + 1))
    done
    if [[ "$pull_rc" -ne 0 ]]; then
      if [[ -n "$pull_err" ]]; then
        printf '%s\n' "$pull_err" | tail -20 | while IFS= read -r line; do
          log_tee "   [pull] $line"
        done
      fi
      log_tee " ${SYM_FAIL} required image ${img} could not be pulled; aborting before service stop"
      exit 1
    fi
  done

  log_tee " ${SYM_OK} all ${#imgs[@]} container images verified in local storage"
  return 0
}

# Prints 1, -1, or 0. Always returns 0 so a "less than" result is not a failure.
compare_agreement_versions() {
  local left="$1"
  local right="$2"
  local left_rest="$left"
  local right_rest="$right"
  local left_part=""
  local right_part=""
  while [[ -n "$left_rest" || -n "$right_rest" ]]; do
    if [[ "$left_rest" == *.* ]]; then
      left_part="${left_rest%%.*}"
      left_rest="${left_rest#*.}"
    else
      left_part="$left_rest"
      left_rest=""
    fi
    if [[ "$right_rest" == *.* ]]; then
      right_part="${right_rest%%.*}"
      right_rest="${right_rest#*.}"
    else
      right_part="$right_rest"
      right_rest=""
    fi
    [[ -n "$left_part" ]] || left_part=0
    [[ -n "$right_part" ]] || right_part=0
    if [[ ! "$left_part" =~ ^[0-9]+$ ]]; then
      left_part=0
    fi
    if [[ ! "$right_part" =~ ^[0-9]+$ ]]; then
      right_part=0
    fi
    if (( 10#$left_part > 10#$right_part )); then
      printf '%s\n' '1'
      return 0
    fi
    if (( 10#$left_part < 10#$right_part )); then
      printf '%s\n' '-1'
      return 0
    fi
  done
  printf '%s\n' '0'
  return 0
}

# Lowercase SHA-256 hex of one file, or empty when it cannot be hashed.
file_sha256() {
  local file="$1"
  local sum=""
  if command -v sha256sum >/dev/null 2>&1; then
    sum=$(sha256sum "$file" 2>/dev/null | awk '{print $1}' | tr 'A-F' 'a-f') || true
  else
    sum=$(shasum -a 256 "$file" 2>/dev/null | awk '{print $1}' | tr 'A-F' 'a-f') || true
  fi
  printf '%s\n' "$sum"
}

# Prints the real agreement file when it stays inside the agreements directory.
resolve_staged_agreement_file() {
  local agreements_root="$1"
  local rel="$2"
  local root_real=""
  local file_real=""
  if [[ -z "$rel" || "$rel" == "null" || "$rel" == /* ]]; then
    return 1
  fi
  if [[ "$rel" == *$'\n'* || "$rel" == *$'\r'* ]]; then
    return 1
  fi
  root_real=$(realpath "$agreements_root" 2>/dev/null) || return 1
  if [[ ! -f "${agreements_root}/${rel}" ]]; then
    return 1
  fi
  file_real=$(realpath "${agreements_root}/${rel}" 2>/dev/null) || return 1
  case "$file_real" in
    "$root_real"/*) printf '%s\n' "$file_real" ;;
    *) return 1 ;;
  esac
}

# Stops the update when a required agreement was not accepted. sudo.pass is removed.
refuse_staged_agreements() {
  local message="$1"
  log_tee " ${SYM_FAIL} ${message}"
  rm -f "${UPDATES_DIR}/sudo.pass" || true
  exit 1
}

# True when accepted-agreements.json covers one required agreement for this staged version.
accepted_file_covers_agreement() {
  local accepted="$1"
  local manifest="$2"
  local kind="$3"
  local required_version="$4"
  local staged="" authority="" version="" locale="" sha="" rel="" manifest_sha="" real_file="" actual=""
  [[ -f "$accepted" ]] || return 1
  staged=$(jq -r '.stagedVersion // ""' "$accepted" 2>/dev/null || true)
  [[ "$staged" == "$VERSION_DIR_NAME" ]] || return 1
  authority=$(jq -r 'if .authorityConfirmed == true then "true" else "false" end' "$accepted" 2>/dev/null || true)
  [[ "$authority" == "true" ]] || return 1
  version=$(jq -r --arg kind "$kind" '.[$kind].version // ""' "$accepted" 2>/dev/null || true)
  [[ "$version" == "$required_version" ]] || return 1
  locale=$(jq -r --arg kind "$kind" '.[$kind].locale // ""' "$accepted" 2>/dev/null || true)
  sha=$(jq -r --arg kind "$kind" '.[$kind].sha256 // ""' "$accepted" 2>/dev/null || true)
  rel=$(jq -r --arg kind "$kind" '.[$kind].file // ""' "$accepted" 2>/dev/null || true)
  manifest_sha=$(jq -r --arg kind "$kind" --arg loc "$locale" '.[$kind].locales[$loc].sha256 // ""' "$manifest" 2>/dev/null || true)
  [[ -n "$sha" && "$sha" == "$manifest_sha" ]] || return 1
  real_file=$(resolve_staged_agreement_file "${NEW_UPDATE_DIR}/agreements" "$rel") || return 1
  actual=$(file_sha256 "$real_file")
  [[ "$actual" == "$sha" ]]
}

# Builds accepted-agreements.json from the CLI flags after the staged file digest matches the manifest.
write_cli_accepted_agreements() {
  local manifest="$1"
  local locale="$2"
  local lic_needs="$3"
  local svc_needs="$4"
  local req_lic="$5"
  local req_svc="$6"
  local agreements_root="${NEW_UPDATE_DIR}/agreements"
  local lic_json="null"
  local svc_json="null"
  local kind="" required="" use_locale="" rel="" expected="" real_file="" actual="" obj=""
  local accepted_at="" os_user="" tmp=""
  for kind in license service; do
    if [[ "$kind" == "license" && "$lic_needs" != "true" ]]; then
      continue
    fi
    if [[ "$kind" == "service" && "$svc_needs" != "true" ]]; then
      continue
    fi
    if [[ "$kind" == "license" ]]; then
      required="$req_lic"
    else
      required="$req_svc"
    fi
    use_locale="$locale"
    if ! jq -e --arg kind "$kind" --arg loc "$use_locale" '.[$kind].locales[$loc] | type == "object"' "$manifest" >/dev/null 2>&1; then
      use_locale="en"
    fi
    if ! jq -e --arg kind "$kind" --arg loc "$use_locale" '.[$kind].locales[$loc] | type == "object"' "$manifest" >/dev/null 2>&1; then
      refuse_staged_agreements "staged ${kind} text for locale ${locale} was not found in the agreements manifest"
    fi
    rel=$(jq -r --arg kind "$kind" --arg loc "$use_locale" '.[$kind].locales[$loc].file // ""' "$manifest")
    expected=$(jq -r --arg kind "$kind" --arg loc "$use_locale" '.[$kind].locales[$loc].sha256 // ""' "$manifest")
    real_file=$(resolve_staged_agreement_file "$agreements_root" "$rel") || refuse_staged_agreements "staged ${kind} file is outside the agreements directory"
    actual=$(file_sha256 "$real_file")
    if [[ -z "$actual" || "$actual" != "$expected" ]]; then
      refuse_staged_agreements "staged ${kind} text does not match the published checksum"
    fi
    obj=$(jq -nc --arg version "$required" --arg locale "$use_locale" --arg sha256 "$actual" --arg file "$rel" '{version:$version,locale:$locale,sha256:$sha256,file:$file}') || refuse_staged_agreements "accepted agreements file could not be written"
    if [[ "$kind" == "license" ]]; then
      lic_json="$obj"
    else
      svc_json="$obj"
    fi
  done
  accepted_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  os_user=$(id -un)
  mkdir -p "${UPDATES_DIR}" || refuse_staged_agreements "accepted agreements file could not be written"
  tmp=$(mktemp "${UPDATES_DIR}/accepted-agreements.json.XXXXXX") || refuse_staged_agreements "accepted agreements file could not be written"
  if ! jq -n \
    --arg stagedVersion "$VERSION_DIR_NAME" \
    --arg acceptedAt "$accepted_at" \
    --arg osUser "$os_user" \
    --argjson license "$lic_json" \
    --argjson service "$svc_json" \
    '{stagedVersion:$stagedVersion,acceptedAt:$acceptedAt,osUser:$osUser,source:"cli_update",actorType:"cli_os_user",authorityConfirmed:true}
     + (if $license == null then {} else {license:$license} end)
     + (if $service == null then {} else {service:$service} end)' > "$tmp"; then
    rm -f "$tmp"
    refuse_staged_agreements "accepted agreements file could not be written"
  fi
  if ! mv "$tmp" "${UPDATES_DIR}/accepted-agreements.json"; then
    rm -f "$tmp"
    refuse_staged_agreements "accepted agreements file could not be written"
  fi
  chmod 600 "${UPDATES_DIR}/accepted-agreements.json" || refuse_staged_agreements "accepted agreements file could not be written"
  log_tee " ${SYM_OK} command-line agreement acceptance recorded for v${VERSION_DIR_NAME}"
}

# Older kits have no agreements manifest and skip this check.
# A manifest that still needs acceptance must already have a matching
# accepted-agreements.json, or matching CLI accept flags that write that file.
# This runs before services are stopped.
check_staged_agreements() {
  local manifest="${NEW_UPDATE_DIR}/agreements/manifest.json"
  if [[ ! -f "$manifest" ]]; then
    log_tee " ${SYM_OK} staged kit has no agreements manifest; agreement check skipped"
    return 0
  fi
  if ! command -v jq >/dev/null 2>&1; then
    refuse_staged_agreements "jq is required to read the staged agreements manifest"
  fi
  local db_name raw lic_cur svc_acc svc_cur req_lic req_svc
  local lic_needs="false" svc_needs="false" cmp=""
  db_name="$(get_postgres_db_name)"
  raw=$(podman exec db psql -U postgres -d "$db_name" -tAc "SELECT COALESCE(license_version, '') || '|' || CASE WHEN service_accepted THEN 'true' ELSE 'false' END || '|' || COALESCE(service_version, '') FROM app.instance WHERE id = 1" 2>/dev/null || true)
  raw=$(printf '%s' "$raw" | tr -d '[:space:]')
  if [[ -z "$raw" || "$raw" != *"|"* ]]; then
    refuse_staged_agreements "could not read the current license and service agreement state from the database"
  fi
  lic_cur="${raw%%|*}"
  raw="${raw#*|}"
  svc_acc="${raw%%|*}"
  svc_cur="${raw#*|}"
  req_lic=$(jq -r 'if (.license.version | type) == "string" then .license.version else "" end' "$manifest" 2>/dev/null || true)
  req_svc=$(jq -r 'if (.service.version | type) == "string" then .service.version else "" end' "$manifest" 2>/dev/null || true)
  if [[ -n "$req_lic" ]]; then
    if [[ -z "$lic_cur" ]]; then
      lic_needs="true"
    else
      cmp=$(compare_agreement_versions "$req_lic" "$lic_cur")
      if [[ "$cmp" == "1" ]]; then
        lic_needs="true"
      fi
    fi
  fi
  if [[ -n "$req_svc" ]]; then
    if [[ "$svc_acc" != "true" || -z "$svc_cur" ]]; then
      svc_needs="true"
    else
      cmp=$(compare_agreement_versions "$req_svc" "$svc_cur")
      if [[ "$cmp" == "1" ]]; then
        svc_needs="true"
      fi
    fi
  fi
  if [[ "$lic_needs" != "true" && "$svc_needs" != "true" ]]; then
    rm -f "${UPDATES_DIR}/accepted-agreements.json" || true
    log_tee " ${SYM_OK} staged agreements are already accepted"
    return 0
  fi
  local accepted="${UPDATES_DIR}/accepted-agreements.json"
  local covered="true"
  if [[ "$lic_needs" == "true" ]]; then
    accepted_file_covers_agreement "$accepted" "$manifest" "license" "$req_lic" || covered="false"
  fi
  if [[ "$covered" == "true" && "$svc_needs" == "true" ]]; then
    accepted_file_covers_agreement "$accepted" "$manifest" "service" "$req_svc" || covered="false"
  fi
  if [[ "$covered" == "true" ]]; then
    log_tee " ${SYM_OK} staged agreement acceptance file matches v${VERSION_DIR_NAME}"
    return 0
  fi
  local cli_ok="true"
  local locale="${UPDATE_CLI_ACCEPT_LOCALE:-en}"
  if [[ "$lic_needs" == "true" && "${UPDATE_CLI_ACCEPT_LICENSE_VERSION:-}" != "$req_lic" ]]; then
    cli_ok="false"
  fi
  if [[ "$svc_needs" == "true" && "${UPDATE_CLI_ACCEPT_SERVICE_VERSION:-}" != "$req_svc" ]]; then
    cli_ok="false"
  fi
  if [[ "$cli_ok" == "true" ]]; then
    if [[ "$locale" != "en" && "$locale" != "ru" ]]; then
      refuse_staged_agreements "--accept-locale must be en or ru"
    fi
    write_cli_accepted_agreements "$manifest" "$locale" "$lic_needs" "$svc_needs" "$req_lic" "$req_svc"
    return 0
  fi
  local names="" flags=""
  if [[ "$lic_needs" == "true" ]]; then
    names="Software License v${req_lic}"
    flags="--accept-license-version ${req_lic}"
  fi
  if [[ "$svc_needs" == "true" ]]; then
    if [[ -n "$names" ]]; then
      names="${names}, Service Agreement v${req_svc}"
      flags="${flags} --accept-service-version ${req_svc}"
    else
      names="Service Agreement v${req_svc}"
      flags="--accept-service-version ${req_svc}"
    fi
  fi
  log_tee "   Accept them in the application, in Cockpit, or rerun with ${flags}"
  refuse_staged_agreements "updated agreements must be accepted before the update can continue: ${names}"
}

# Errexit is off for the run sequence, matching the previous apply-update.sh main.
# Fatal steps exit explicitly so a best-effort command cannot abort the phase.
set +e

validate_inputs
check_compatibility
check_staged_agreements
verify_instance_state
validate_sudo_password
ensure_images_present
exit 0
