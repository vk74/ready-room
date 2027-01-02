#!/usr/bin/env bash
#
# Version: 0.29.26
# Purpose: Print a JSON health snapshot for the admin panel.
# File: admin-health-status.sh
# Logic: Default mode reports container state, live probes, host checks, and
#        firewall status without reading app.secrets.env. --privileged-host
#        prints UFW and fail2ban only. --secrets prints container credentials
#        after a root or sudo password check. A non-root secrets read uses
#        sudo -S grep with that password when the env file is not readable
#        by the current user. Each container also reports CPU percent, memory,
#        and a disk usage figure (volume, state directory, or container layer).
#
# Changes in v0.29.26:
# - The fs S3 probe checks the TCP listener with nc, because the S3 gateway requires a client certificate.
# - The state probe pings Valkey over TLS when the internal state certificate is mounted, and over plain TCP otherwise.
# - The be probe runs ./api --healthcheck, which follows the internal TLS configuration of the container.
#
# Changes in v0.29.24:
# - letsencrypt TLS check falls back to the ACME certificate stored in reverse-proxy (/data/caddy/certificates) when openssl s_client cannot read the peer certificate, as with OpenSSL 3.0 against the x25519mlkem768-only handshake.
# - letsencrypt TLS check reports fail for an expired certificate and warn when it expires within 14 days, the same as manual mode.
#
# Changes in v0.28.12:
# - Container JSON adds cpu_percent, disk_usage_bytes, and disk_source.
# - Disk sizes for db_data, state_data, and fs_data use Options.device before Mountpoint, and retry du through podman unshare when the directory is not readable.
#
# Changes in v0.28.11:
# - Initial health snapshot for containers, host checks, firewall, and secrets.
#

set -euo pipefail

MODE="default"
DEPLOYMENT_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --privileged-host)
      MODE="privileged"
      shift
      ;;
    --secrets)
      MODE="secrets"
      shift
      ;;
    --*)
      printf 'ERROR: unknown option: %s\n' "$1" >&2
      exit 1
      ;;
    *)
      if [[ -n "${DEPLOYMENT_DIR}" ]]; then
        printf 'ERROR: unexpected argument: %s\n' "$1" >&2
        exit 1
      fi
      DEPLOYMENT_DIR="$1"
      shift
      ;;
  esac
done

if [[ -z "${DEPLOYMENT_DIR}" ]]; then
  printf 'ERROR: usage: admin-health-status.sh <deployment-dir> [--privileged-host | --secrets]\n' >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  printf 'ERROR: jq is required to format health status\n' >&2
  exit 1
fi
if [[ ! -d "${DEPLOYMENT_DIR}" ]]; then
  printf 'ERROR: deployment directory not found: %s\n' "${DEPLOYMENT_DIR}" >&2
  exit 1
fi

_runtime_dir="/run/user/$(id -u)"
if [[ -d "${_runtime_dir}" ]]; then
  export XDG_RUNTIME_DIR="${_runtime_dir}"
fi

CONFIG_DIR="${DEPLOYMENT_DIR}/config"
WORK_DIR="$(mktemp -d)"
CONTAINERS_JSONL="${WORK_DIR}/containers.jsonl"
CHECKS_JSONL="${WORK_DIR}/checks.jsonl"
MEM_FILE="${WORK_DIR}/mem.tsv"
DISK_FILE="${WORK_DIR}/disk.tsv"
LAYER_FILE="${WORK_DIR}/layer.tsv"
: > "${CONTAINERS_JSONL}"
: > "${CHECKS_JSONL}"
: > "${MEM_FILE}"
: > "${DISK_FILE}"
: > "${LAYER_FILE}"

cleanup() {
  unset SUDO_PASSWORD || true
  if [[ -n "${WORK_DIR:-}" && -d "${WORK_DIR}" ]]; then
    rm -rf "${WORK_DIR}"
  fi
}
trap cleanup EXIT

HAVE_PODMAN=0
if command -v podman >/dev/null 2>&1; then
  HAVE_PODMAN=1
fi

PREREQ_LOADED=0
PREREQ_PRESENT=0
APP_PREREQ_APT_PACKAGES=""
APP_PREREQ_COCKPIT_PACKAGES=""
APP_PREREQ_UNPRIVILEGED_PORT_START="80"
APP_PREREQ_UFW_PORTS="80/tcp 443/tcp"
SUDO_PASSWORD=""
ALLOWED_ITEMS=()

pgadmin_enabled="false"
db_name="maindb"
s3_port="8333"
valkey_port="6379"
fe_port="80"

container_state="missing"
health_status="none"
failing_streak=0
last_output=""
status_text=""
quadlet_drift="false"
systemd_state="unknown"
MEM_USAGE_BYTES=0
MEM_LIMIT_BYTES=0
MEM_PERCENT="0"
PROBES_FILE=""
ufw_out=""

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

json_bool() {
  if [[ "$1" == "true" ]]; then
    printf 'true'
  else
    printf 'false'
  fi
}

json_array_from_args() {
  if [[ "$#" -eq 0 ]]; then
    printf '[]'
    return 0
  fi
  printf '%s\n' "$@" | jq -R . | jq -s .
}

port_or() {
  if [[ "${1:-}" =~ ^[0-9]+$ ]]; then
    printf '%s' "$1"
  else
    printf '%s' "$2"
  fi
}

run_priv() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  else
    sudo -n "$@"
  fi
}

read_app_key() {
  local key="$1" file="${CONFIG_DIR}/app.env" line=""
  if [[ -f "${file}" ]]; then
    line="$(grep "^${key}=" "${file}" 2>/dev/null | head -1 | cut -d= -f2- || true)"
  fi
  clean_env_val "${line}"
}

privileged_read_key() {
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

privileged_has_key() {
  local file="$1" key="$2"
  if [[ -r "${file}" ]]; then
    grep -q "^${key}=" "${file}" 2>/dev/null
    return
  fi
  if [[ "$(id -u)" -eq 0 && -f "${file}" ]]; then
    grep -q "^${key}=" "${file}" 2>/dev/null
    return
  fi
  if [[ -n "${SUDO_PASSWORD:-}" ]]; then
    printf '%s\n' "${SUDO_PASSWORD}" | sudo -S grep -q "^${key}=" "${file}" 2>/dev/null
    return
  fi
  return 1
}

read_secret_value() {
  local key="$1"
  local app_file="${CONFIG_DIR}/app.env"
  local sec_file="${CONFIG_DIR}/app.secrets.env"
  if privileged_has_key "${sec_file}" "${key}"; then
    privileged_read_key "${sec_file}" "${key}"
    return 0
  fi
  privileged_read_key "${app_file}" "${key}"
}

load_prerequisites() {
  local conf="${DEPLOYMENT_DIR}/prerequisites.conf"
  if [[ "${PREREQ_LOADED}" -eq 1 ]]; then
    return 0
  fi
  PREREQ_PRESENT=0
  if [[ -f "${conf}" ]]; then
    # shellcheck source=/dev/null
    source "${conf}"
    PREREQ_PRESENT=1
  fi
  if [[ -z "${APP_PREREQ_UNPRIVILEGED_PORT_START:-}" || ! "${APP_PREREQ_UNPRIVILEGED_PORT_START}" =~ ^[0-9]+$ ]]; then
    APP_PREREQ_UNPRIVILEGED_PORT_START=80
  fi
  if [[ -z "${APP_PREREQ_UFW_PORTS// }" ]]; then
    APP_PREREQ_UFW_PORTS="80/tcp 443/tcp"
  fi
  PREREQ_LOADED=1
}

read_runtime_ports() {
  local enabled
  enabled="$(read_app_key APP_PGADMIN_ENABLED)"
  enabled="$(printf '%s' "${enabled}" | tr '[:upper:]' '[:lower:]')"
  if [[ "${enabled}" == "true" ]]; then
    pgadmin_enabled="true"
  else
    pgadmin_enabled="false"
  fi
  db_name="$(read_app_key APP_POSTGRES_DB)"
  [[ -z "${db_name}" ]] && db_name="maindb"
  s3_port="$(port_or "$(read_app_key APP_FS_S3_PORT)" 8333)"
  valkey_port="$(port_or "$(read_app_key APP_VALKEY_PORT)" 6379)"
  fe_port="$(port_or "$(read_app_key APP_FE_PORT)" 80)"
}

ere_escape() {
  printf '%s' "$1" | sed -e 's/[^^]/[&]/g' -e 's/\^/\\^/g'
}

ufw_has_admin_from() {
  local token="$1" esc
  [[ -z "${token}" ]] && return 1
  esc="$(ere_escape "${token}")"
  printf '%s\n' "${ufw_out}" | grep -qE "9090.*ALLOW.*${esc}"
}

ufw_admin_any() {
  local line
  while IFS= read -r line; do
    [[ "${line}" == *"9090/tcp"* ]] || continue
    [[ "${line}" == *"ALLOW"* ]] || continue
    [[ "${line}" == *"Anywhere"* ]] || continue
    [[ "${line}" == *"(v6)"* ]] && continue
    return 0
  done <<< "${ufw_out}"
  return 1
}

split_allowed() {
  local raw="$1" item
  local -a parts=()
  ALLOWED_ITEMS=()
  raw="${raw//,/ }"
  IFS=' ' read -r -a parts <<< "${raw}" || true
  if [[ ${#parts[@]} -eq 0 ]]; then
    return 0
  fi
  for item in "${parts[@]}"; do
    [[ -n "${item}" ]] && ALLOWED_ITEMS+=("${item}")
  done
}

parse_size_bytes() {
  local raw num unit out
  raw="$(printf '%s' "${1:-}" | tr -d '[:space:]')"
  if [[ ! "${raw}" =~ ^([0-9]+([.][0-9]+)?)([A-Za-z]+)?$ ]]; then
    printf '0'
    return 0
  fi
  num="${BASH_REMATCH[1]}"
  unit="${BASH_REMATCH[3]}"
  out="$(awk -v n="${num}" -v u="${unit}" 'BEGIN {
    mult = 1
    uu = toupper(u)
    if (uu == "" || uu == "B") mult = 1
    else if (uu == "KB" || uu == "K") mult = 1000
    else if (uu == "MB" || uu == "M") mult = 1000000
    else if (uu == "GB" || uu == "G") mult = 1000000000
    else if (uu == "TB" || uu == "T") mult = 1000000000000
    else if (uu == "KIB") mult = 1024
    else if (uu == "MIB") mult = 1048576
    else if (uu == "GIB") mult = 1073741824
    else if (uu == "TIB") mult = 1099511627776
    printf "%.0f", n * mult
  }')"
  if [[ "${out}" =~ ^[0-9]+$ ]]; then
    printf '%s' "${out}"
  else
    printf '0'
  fi
}

normalize_percent() {
  awk -v p="$1" 'BEGIN {
    gsub(/%/, "", p)
    gsub(/[[:space:]]/, "", p)
    if (p ~ /^[0-9]+([.][0-9]+)?$/) printf "%.2f", p + 0
    else printf "0"
  }'
}

readable_dir_bytes() {
  local path="$1" bytes="" kb="" du_out="" du_rc=0
  if [[ -z "${path}" || ! -e "${path}" ]]; then
    printf '0'
    return 0
  fi
  du_out="$(du -sb "${path}" 2>/dev/null)" || du_rc=$?
  if [[ "${du_rc}" -eq 0 ]]; then
    bytes="$(printf '%s\n' "${du_out}" | head -1 | cut -f1)"
  fi
  if [[ "${du_rc}" -ne 0 || ! "${bytes}" =~ ^[0-9]+$ ]]; then
    bytes=""
    if [[ "${HAVE_PODMAN}" -eq 1 ]]; then
      du_rc=0
      du_out="$(podman unshare du -sb "${path}" 2>/dev/null)" || du_rc=$?
      if [[ "${du_rc}" -eq 0 ]]; then
        bytes="$(printf '%s\n' "${du_out}" | head -1 | cut -f1)"
      fi
    fi
  fi
  if [[ ! "${bytes}" =~ ^[0-9]+$ ]]; then
    kb="$(du -sk "${path}" 2>/dev/null | head -1 | awk '{print $1}' || true)"
    if [[ "${kb}" =~ ^[0-9]+$ ]]; then
      bytes=$((kb * 1024))
    else
      bytes=0
    fi
  fi
  printf '%s' "${bytes}"
}

volume_host_path() {
  local vol_name="$1" dev="" mp=""
  if [[ "${HAVE_PODMAN}" -ne 1 ]]; then
    printf ''
    return 0
  fi
  dev="$(podman volume inspect "${vol_name}" --format '{{index .Options "device"}}' 2>/dev/null || true)"
  if [[ "${dev}" == /* && -e "${dev}" ]]; then
    printf '%s' "${dev}"
    return 0
  fi
  mp="$(podman volume inspect "${vol_name}" --format '{{.Mountpoint}}' 2>/dev/null || true)"
  if [[ -n "${mp}" && -e "${mp}" ]]; then
    printf '%s' "${mp}"
    return 0
  fi
  printf ''
}

record_disk() {
  local name="$1" bytes="$2" source="$3"
  [[ "${bytes}" =~ ^[0-9]+$ ]] || bytes=0
  printf '%s\t%s\t%s\n' "${name}" "${bytes}" "${source}" >> "${DISK_FILE}"
}

collect_disk_stats() {
  local path="" bytes="" layer_line="" layer_name="" layer_rest="" layer_rw="" layer_bytes=""
  local proxy_state="" caddy_path="" proxy_bytes=0 proxy_source=""
  : > "${DISK_FILE}"
  : > "${LAYER_FILE}"
  path="$(volume_host_path db_data)"
  bytes=0
  if [[ -n "${path}" ]]; then
    bytes="$(readable_dir_bytes "${path}")"
  fi
  record_disk db "${bytes}" "db_data volume"
  path="$(volume_host_path state_data)"
  bytes=0
  if [[ -n "${path}" ]]; then
    bytes="$(readable_dir_bytes "${path}")"
  fi
  record_disk state "${bytes}" "state_data volume"
  path="$(volume_host_path fs_data)"
  bytes=0
  if [[ -n "${path}" ]]; then
    bytes="$(readable_dir_bytes "${path}")"
  fi
  record_disk fs "${bytes}" "fs_data volume"
  path="${CONFIG_DIR}/state/pgadmin"
  bytes=0
  if [[ -e "${path}" ]]; then
    bytes="$(readable_dir_bytes "${path}")"
  fi
  record_disk pgadmin "${bytes}" "pgadmin data"
  proxy_state="${CONFIG_DIR}/state/reverse-proxy"
  caddy_path="$(volume_host_path caddy_data)"
  proxy_bytes=0
  proxy_source=""
  if [[ -e "${proxy_state}" ]]; then
    bytes="$(readable_dir_bytes "${proxy_state}")"
    proxy_bytes=$((proxy_bytes + bytes))
    proxy_source="reverse-proxy state"
  fi
  if [[ -n "${caddy_path}" ]]; then
    bytes="$(readable_dir_bytes "${caddy_path}")"
    proxy_bytes=$((proxy_bytes + bytes))
    if [[ -n "${proxy_source}" ]]; then
      proxy_source="${proxy_source} + caddy_data"
    else
      proxy_source="caddy_data"
    fi
  fi
  [[ -n "${proxy_source}" ]] || proxy_source="reverse-proxy state + caddy_data"
  record_disk reverse-proxy "${proxy_bytes}" "${proxy_source}"
  if [[ "${HAVE_PODMAN}" -ne 1 ]]; then
    return 0
  fi
  while IFS= read -r layer_line; do
    [[ -z "${layer_line}" ]] && continue
    layer_name="${layer_line%%|*}"
    layer_rest="${layer_line#*|}"
    layer_rw="${layer_rest%% (*}"
    layer_rw="$(trim "${layer_rw}")"
    layer_bytes="$(parse_size_bytes "${layer_rw}")"
    printf '%s\t%s\n' "${layer_name}" "${layer_bytes}" >> "${LAYER_FILE}"
  done < <(podman ps -a --size --format '{{.Names}}|{{.Size}}' 2>/dev/null || true)
  for layer_name in fe be worker; do
    layer_bytes="$(awk -F '\t' -v n="${layer_name}" '$1==n {print $2; exit}' "${LAYER_FILE}" 2>/dev/null || true)"
    [[ "${layer_bytes}" =~ ^[0-9]+$ ]] || layer_bytes=0
    record_disk "${layer_name}" "${layer_bytes}" "container layer"
  done
}

collect_mem_stats() {
  local line cname rest cpu usage perc left right ub lb pn
  : > "${MEM_FILE}"
  if [[ "${HAVE_PODMAN}" -ne 1 ]]; then
    return 0
  fi
  while IFS= read -r line; do
    [[ -z "${line}" ]] && continue
    cname="${line%%|*}"
    rest="${line#*|}"
    cpu="${rest%%|*}"
    rest="${rest#*|}"
    usage="${rest%%|*}"
    perc="${rest#*|}"
    left="$(printf '%s' "${usage}" | awk -F'/' '{gsub(/^[ \t]+|[ \t]+$/, "", $1); print $1}')"
    right="$(printf '%s' "${usage}" | awk -F'/' '{gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2}')"
    ub="$(parse_size_bytes "${left}")"
    lb="$(parse_size_bytes "${right}")"
    pn="$(normalize_percent "${perc}")"
    cpu="$(normalize_percent "${cpu}")"
    printf '%s\t%s\t%s\t%s\t%s\n' "${cname}" "${cpu}" "${ub}" "${lb}" "${pn}" >> "${MEM_FILE}"
  done < <(podman stats --no-stream --format '{{.Name}}|{{.CPUPerc}}|{{.MemUsage}}|{{.MemPerc}}' 2>/dev/null || true)
}

apply_mem() {
  local name="$1" line cpu="" ub="" lb="" pn="" pid="" cg="" usage="" disk_line=""
  MEM_USAGE_BYTES=0
  MEM_LIMIT_BYTES=0
  MEM_PERCENT="0"
  CPU_PERCENT="0"
  DISK_USAGE_BYTES=0
  DISK_SOURCE=""
  line="$(awk -F '\t' -v n="${name}" '$1==n {print; exit}' "${MEM_FILE}" 2>/dev/null || true)"
  if [[ -n "${line}" ]]; then
    cpu="$(printf '%s' "${line}" | awk -F '\t' '{print $2}')"
    ub="$(printf '%s' "${line}" | awk -F '\t' '{print $3}')"
    lb="$(printf '%s' "${line}" | awk -F '\t' '{print $4}')"
    pn="$(printf '%s' "${line}" | awk -F '\t' '{print $5}')"
    [[ "${cpu}" =~ ^[0-9]+([.][0-9]+)?$ ]] || cpu=0
    [[ "${ub}" =~ ^[0-9]+$ ]] || ub=0
    [[ "${lb}" =~ ^[0-9]+$ ]] || lb=0
    [[ "${pn}" =~ ^[0-9]+([.][0-9]+)?$ ]] || pn=0
    CPU_PERCENT="${cpu}"
    MEM_USAGE_BYTES="${ub}"
    MEM_LIMIT_BYTES="${lb}"
    MEM_PERCENT="${pn}"
  elif [[ "${HAVE_PODMAN}" -eq 1 && "${container_state}" != "missing" ]]; then
    lb="$(podman inspect "${name}" --format '{{.HostConfig.Memory}}' 2>/dev/null || printf '0')"
    [[ "${lb}" =~ ^[0-9]+$ ]] || lb=0
    MEM_LIMIT_BYTES="${lb}"
    pid="$(podman inspect "${name}" --format '{{.State.Pid}}' 2>/dev/null || printf '0')"
    if [[ "${pid}" =~ ^[0-9]+$ && "${pid}" -gt 0 && -r "/proc/${pid}/cgroup" ]]; then
      cg="$(awk -F: '$1=="0" {print $3; exit}' "/proc/${pid}/cgroup" 2>/dev/null || true)"
      if [[ -n "${cg}" && -r "/sys/fs/cgroup${cg}/memory.current" ]]; then
        usage="$(tr -d '[:space:]' < "/sys/fs/cgroup${cg}/memory.current" 2>/dev/null || printf '0')"
        if [[ "${usage}" =~ ^[0-9]+$ ]]; then
          MEM_USAGE_BYTES="${usage}"
        fi
      fi
    fi
    if [[ "${MEM_LIMIT_BYTES}" -gt 0 ]]; then
      MEM_PERCENT="$(awk -v u="${MEM_USAGE_BYTES}" -v l="${MEM_LIMIT_BYTES}" 'BEGIN { printf "%.2f", (u / l) * 100 }')"
    fi
  fi
  disk_line="$(awk -F '\t' -v n="${name}" '$1==n {print; exit}' "${DISK_FILE}" 2>/dev/null || true)"
  if [[ -n "${disk_line}" ]]; then
    DISK_USAGE_BYTES="$(printf '%s' "${disk_line}" | awk -F '\t' '{print $2}')"
    DISK_SOURCE="$(printf '%s' "${disk_line}" | awk -F '\t' '{print $3}')"
    [[ "${DISK_USAGE_BYTES}" =~ ^[0-9]+$ ]] || DISK_USAGE_BYTES=0
  fi
}

inspect_container() {
  local name="$1" meta rest hc_test tpl log_json
  container_state="missing"
  health_status="none"
  failing_streak=0
  last_output=""
  status_text=""
  quadlet_drift="false"
  systemd_state="$(systemctl --user is-active "${name}.service" 2>/dev/null || true)"
  systemd_state="$(trim "${systemd_state}")"
  [[ -z "${systemd_state}" ]] && systemd_state="unknown"
  if [[ "${HAVE_PODMAN}" -ne 1 ]]; then
    return 0
  fi
  status_text="$(podman ps -a --filter "name=^${name}$" --format '{{.Status}}' 2>/dev/null | head -1 || true)"
  status_text="$(trim "${status_text}")"
  if ! podman inspect "${name}" >/dev/null 2>&1; then
    return 0
  fi
  meta="$(podman inspect "${name}" --format '{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{end}}|{{if .State.Health}}{{.State.Health.FailingStreak}}{{end}}' 2>/dev/null || true)"
  container_state="${meta%%|*}"
  rest="${meta#*|}"
  health_status="${rest%%|*}"
  failing_streak="${rest#*|}"
  [[ -z "${container_state}" ]] && container_state="missing"
  health_status="$(trim "${health_status}")"
  [[ -z "${health_status}" ]] && health_status="none"
  failing_streak="$(trim "${failing_streak}")"
  [[ "${failing_streak}" =~ ^[0-9]+$ ]] || failing_streak=0
  log_json="$(podman inspect "${name}" --format '{{if .State.Health}}{{json .State.Health.Log}}{{else}}null{{end}}' 2>/dev/null || printf 'null')"
  last_output="$(printf '%s' "${log_json}" | jq -r 'if type=="array" and length>0 then (.[-1].Output // "") else "" end' 2>/dev/null || true)"
  last_output="$(trim "${last_output}")"
  hc_test="$(podman inspect "${name}" --format '{{if .Config.Healthcheck}}{{range .Config.Healthcheck.Test}}{{.}} {{end}}{{end}}' 2>/dev/null || true)"
  tpl="${DEPLOYMENT_DIR}/quadlet-templates/${name}.container"
  if printf '%s' "${hc_test}" | grep -qF '/bin/sh -c "'; then
    quadlet_drift="true"
  elif [[ "${health_status}" == "none" && -f "${tpl}" ]] && grep -qE '^[[:space:]]*HealthCmd=' "${tpl}"; then
    quadlet_drift="true"
  fi
}

emit_probe() {
  jq -nc --arg id "$1" --arg label "$2" --arg status "$3" --arg detail "$4" \
    '{id:$id,label:$label,status:$status,detail:$detail}' >> "${PROBES_FILE}"
}

collect_probes() {
  local name="$1" body rc out
  PROBES_FILE="${WORK_DIR}/probes-${name}.jsonl"
  : > "${PROBES_FILE}"
  case "${name}" in
    fs)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "master" "SeaweedFS master" "skip" "container not running"
        emit_probe "filer" "SeaweedFS filer" "skip" "container not running"
        emit_probe "s3" "SeaweedFS S3 gateway" "skip" "container not running"
      else
        body="$(podman exec fs wget -qO- -T 3 http://127.0.0.1:9333/dir/status 2>/dev/null || true)"
        if printf '%s' "${body}" | grep -q 'Topology'; then
          emit_probe "master" "SeaweedFS master" "ok" "Master topology active (port 9333)"
        else
          emit_probe "master" "SeaweedFS master" "fail" "Master :9333/dir/status failed"
        fi
        if podman exec fs wget -qO /dev/null -T 3 http://127.0.0.1:8888/healthz >/dev/null 2>&1; then
          emit_probe "filer" "SeaweedFS filer" "ok" "Filer /healthz 200 OK (port 8888)"
        else
          emit_probe "filer" "SeaweedFS filer" "fail" "Filer :8888/healthz failed"
        fi
        if podman exec fs nc -z -w 3 127.0.0.1 "${s3_port}" </dev/null >/dev/null 2>&1; then
          emit_probe "s3" "SeaweedFS S3 gateway" "ok" "S3 gateway accepting connections (port ${s3_port})"
        else
          emit_probe "s3" "SeaweedFS S3 gateway" "fail" "S3 gateway :${s3_port} not accepting connections"
        fi
      fi
      if [[ "${quadlet_drift}" == "true" ]]; then
        emit_probe "healthcmd_syntax" "Quadlet HealthCmd definition" "fail" "Running container has outdated HealthCmd syntax; click Re-render Units & Restart Stack to fix"
      fi
      ;;
    db)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "pg_isready" "PostgreSQL readiness" "skip" "container not running"
      else
        rc=0
        out="$(podman exec db pg_isready -U postgres -d "${db_name}" 2>&1)" || rc=$?
        out="$(trim "${out}")"
        if [[ "${rc}" -eq 0 ]]; then
          emit_probe "pg_isready" "PostgreSQL readiness" "ok" "${out:-pg_isready: accepting connections}"
        else
          emit_probe "pg_isready" "PostgreSQL readiness" "fail" "${out:-pg_isready failed}"
        fi
      fi
      ;;
    state)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "valkey_ping" "Valkey ping" "skip" "container not running"
      elif podman exec state /bin/sh -c "if [ -f /run/secrets/internal_state.crt ]; then valkey-cli --tls --cert /run/secrets/internal_state.crt --key /run/secrets/internal_state.key --cacert /run/secrets/internal_ca.crt -p ${valkey_port} ping; else valkey-cli -p ${valkey_port} ping; fi | grep -qE 'PONG|NOAUTH'" >/dev/null 2>&1; then
        emit_probe "valkey_ping" "Valkey ping" "ok" "Valkey event loop responsive (port ${valkey_port})"
      else
        emit_probe "valkey_ping" "Valkey ping" "fail" "Valkey ping failed"
      fi
      ;;
    be)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "api_health" "API health" "skip" "container not running"
      elif podman exec be ./api --healthcheck >/dev/null 2>&1; then
        emit_probe "api_health" "API health" "ok" "GET /api/public/health -> 200 OK"
      else
        emit_probe "api_health" "API health" "fail" "GET /api/public/health failed"
      fi
      ;;
    fe)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "http_root" "Frontend HTTP" "skip" "container not running"
      elif podman exec fe wget -qO /dev/null -T 3 "http://127.0.0.1:${fe_port}/" >/dev/null 2>&1; then
        emit_probe "http_root" "Frontend HTTP" "ok" "Nginx serving SPA on port ${fe_port}"
      else
        emit_probe "http_root" "Frontend HTTP" "fail" "Nginx :${fe_port} did not respond"
      fi
      ;;
    reverse-proxy)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "caddy_admin" "Caddy admin API" "skip" "container not running"
      elif podman exec reverse-proxy wget -qO /dev/null -T 3 http://127.0.0.1:2019/config/ >/dev/null 2>&1; then
        emit_probe "caddy_admin" "Caddy admin API" "ok" "Caddy Admin API :2019 active"
      else
        emit_probe "caddy_admin" "Caddy admin API" "fail" "Caddy Admin API :2019 unreachable"
      fi
      ;;
    worker)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "worker_health" "Worker health" "skip" "container not running"
      elif podman exec worker wget -qO /dev/null -T 3 http://127.0.0.1:6060/health >/dev/null 2>&1; then
        emit_probe "worker_health" "Worker health" "ok" "Worker health server :6060/health 200 OK"
      else
        emit_probe "worker_health" "Worker health" "fail" "Worker :6060/health did not respond"
      fi
      ;;
    pgadmin)
      if [[ "${container_state}" != "running" ]]; then
        emit_probe "pgadmin_ping" "pgAdmin ping" "skip" "container not running"
      elif podman exec pgadmin wget -qO /dev/null -T 3 http://127.0.0.1:80/misc/ping >/dev/null 2>&1; then
        emit_probe "pgadmin_ping" "pgAdmin ping" "ok" "pgAdmin /misc/ping 200 OK"
      else
        emit_probe "pgadmin_ping" "pgAdmin ping" "fail" "pgAdmin /misc/ping failed"
      fi
      ;;
  esac
  jq -s '.' "${PROBES_FILE}"
}

emit_container() {
  local name="$1" probes_json
  inspect_container "${name}"
  apply_mem "${name}"
  probes_json="$(collect_probes "${name}")"
  jq -nc \
    --arg name "${name}" \
    --arg systemd_state "${systemd_state}" \
    --arg container_state "${container_state}" \
    --arg status_text "${status_text}" \
    --arg health_status "${health_status}" \
    --arg last_output "${last_output}" \
    --argjson failing_streak "${failing_streak}" \
    --argjson quadlet_drift "$(json_bool "${quadlet_drift}")" \
    --argjson mem_usage_bytes "${MEM_USAGE_BYTES}" \
    --argjson mem_limit_bytes "${MEM_LIMIT_BYTES}" \
    --argjson mem_percent "${MEM_PERCENT}" \
    --argjson cpu_percent "${CPU_PERCENT}" \
    --argjson disk_usage_bytes "${DISK_USAGE_BYTES}" \
    --arg disk_source "${DISK_SOURCE}" \
    --argjson probes "${probes_json}" \
    '{
      name: $name,
      systemd_state: $systemd_state,
      container_state: $container_state,
      status_text: $status_text,
      health_status: $health_status,
      failing_streak: $failing_streak,
      last_output: $last_output,
      quadlet_drift: $quadlet_drift,
      mem_usage_bytes: $mem_usage_bytes,
      mem_limit_bytes: $mem_limit_bytes,
      mem_percent: $mem_percent,
      cpu_percent: $cpu_percent,
      disk_usage_bytes: $disk_usage_bytes,
      disk_source: $disk_source,
      probes: $probes
    }' >> "${CONTAINERS_JSONL}"
}

build_ufw_json() {
  local installed="false" privileged_read="false" active="false"
  local app_ports_ok="false" admin_rules_ok="false"
  local access allowed spec item
  local -a missing=() rules=()
  local missing_json rules_json in_rules=0 line
  load_prerequisites
  access="$(read_app_key APP_FIREWALL_ADMIN_ACCESS)"
  [[ -z "${access}" ]] && access="localhost"
  allowed="$(read_app_key APP_FIREWALL_ADMIN_ALLOWED)"
  if command -v ufw >/dev/null 2>&1; then
    installed="true"
  fi
  ufw_out=""
  if ufw_out="$(run_priv ufw status 2>/dev/null)"; then
    privileged_read="true"
    if printf '%s\n' "${ufw_out}" | grep -q 'Status: active'; then
      active="true"
    fi
  else
    ufw_out=""
  fi
  if [[ "${privileged_read}" == "true" ]]; then
    in_rules=0
    while IFS= read -r line; do
      if [[ "${in_rules}" -eq 0 ]]; then
        if [[ "${line}" == *"----"* ]]; then
          in_rules=1
        fi
        continue
      fi
      line="$(trim "${line}")"
      [[ -n "${line}" ]] && rules+=("${line}")
    done <<< "${ufw_out}"
  fi
  for spec in ${APP_PREREQ_UFW_PORTS}; do
    [[ -z "${spec}" ]] && continue
    if [[ "${privileged_read}" != "true" ]] || ! printf '%s\n' "${ufw_out}" | grep -qE "${spec}.*ALLOW"; then
      missing+=("${spec}")
    fi
  done
  if [[ ${#missing[@]} -eq 0 ]]; then
    app_ports_ok="true"
  fi
  case "${access}" in
    skip)
      admin_rules_ok="true"
      ;;
    localhost)
      if [[ "${privileged_read}" == "true" ]] && ufw_has_admin_from "127.0.0.1"; then
        admin_rules_ok="true"
      fi
      ;;
    any)
      if [[ "${privileged_read}" == "true" ]] && ufw_admin_any; then
        admin_rules_ok="true"
      fi
      ;;
    allowed_ips|allowed_cidr)
      if [[ "${privileged_read}" == "true" ]]; then
        split_allowed "${allowed}"
        if [[ ${#ALLOWED_ITEMS[@]} -gt 0 ]]; then
          admin_rules_ok="true"
          for item in "${ALLOWED_ITEMS[@]}"; do
            if ! ufw_has_admin_from "${item}"; then
              admin_rules_ok="false"
              break
            fi
          done
        fi
      fi
      ;;
    *)
      admin_rules_ok="false"
      ;;
  esac
  if [[ ${#missing[@]} -eq 0 ]]; then
    missing_json="[]"
  else
    missing_json="$(json_array_from_args "${missing[@]}")"
  fi
  if [[ ${#rules[@]} -eq 0 ]]; then
    rules_json="[]"
  else
    rules_json="$(json_array_from_args "${rules[@]}")"
  fi
  jq -n \
    --argjson installed "$(json_bool "${installed}")" \
    --argjson privileged_read "$(json_bool "${privileged_read}")" \
    --argjson active "$(json_bool "${active}")" \
    --argjson app_ports_ok "$(json_bool "${app_ports_ok}")" \
    --argjson missing_ports "${missing_json}" \
    --arg admin_access_mode "${access}" \
    --arg admin_allowed "${allowed}" \
    --argjson admin_rules_ok "$(json_bool "${admin_rules_ok}")" \
    --argjson rules_summary "${rules_json}" \
    '{
      installed: $installed,
      privileged_read: $privileged_read,
      active: $active,
      app_ports_ok: $app_ports_ok,
      missing_ports: $missing_ports,
      admin_access_mode: $admin_access_mode,
      admin_allowed: $admin_allowed,
      admin_rules_ok: $admin_rules_ok,
      rules_summary: $rules_summary
    }'
}

build_fail2ban_json() {
  local installed="false" service_active="false" kit_jail_present="false"
  local action_configured="false" privileged_read="false" jail_active="false" actions_ok="false"
  local jail_path="/etc/fail2ban/jail.d/sshd-kit.local"
  local fb_out="" actions_raw="" cur="" tot="" ban_line="" log_out="" line
  local currently=0 total=0
  local -a banned=() recent=()
  local banned_json recent_json
  if command -v dpkg >/dev/null 2>&1 && dpkg -s fail2ban >/dev/null 2>&1; then
    installed="true"
  fi
  if command -v systemctl >/dev/null 2>&1 && systemctl is-active fail2ban >/dev/null 2>&1; then
    service_active="true"
  fi
  if [[ -f "${jail_path}" ]]; then
    kit_jail_present="true"
    if grep -qE '^[[:space:]]*action[[:space:]]*=' "${jail_path}" 2>/dev/null; then
      action_configured="true"
    fi
  fi
  if fb_out="$(run_priv fail2ban-client status sshd 2>/dev/null)"; then
    privileged_read="true"
    jail_active="true"
    cur="$(printf '%s\n' "${fb_out}" | sed -n 's/.*Currently banned:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1 || true)"
    tot="$(printf '%s\n' "${fb_out}" | sed -n 's/.*Total banned:[[:space:]]*\([0-9][0-9]*\).*/\1/p' | head -1 || true)"
    [[ "${cur}" =~ ^[0-9]+$ ]] && currently="${cur}"
    [[ "${tot}" =~ ^[0-9]+$ ]] && total="${tot}"
    ban_line="$(printf '%s\n' "${fb_out}" | sed -n 's/.*Banned IP list:[[:space:]]*//p' | head -1 || true)"
    ban_line="$(trim "${ban_line}")"
    if [[ -n "${ban_line}" ]]; then
      IFS=' ' read -r -a banned <<< "${ban_line}" || true
    fi
    if ! actions_raw="$(run_priv fail2ban-client get sshd actions 2>/dev/null)"; then
      actions_raw=""
    fi
    actions_raw="$(printf '%s' "${actions_raw}" | tr -d '\r')"
    if [[ -n "${actions_raw}" ]] && ! printf '%s' "${actions_raw}" | grep -qiE 'no actions|empty'; then
      actions_ok="true"
    fi
    if ! log_out="$(run_priv journalctl -u fail2ban -n 15 --no-pager -o short-iso 2>/dev/null)"; then
      log_out=""
    fi
    if [[ -z "${log_out//[[:space:]]/}" ]]; then
      if [[ -r /var/log/fail2ban.log ]]; then
        log_out="$(tail -n 15 /var/log/fail2ban.log 2>/dev/null || true)"
      else
        log_out="$(run_priv tail -n 15 /var/log/fail2ban.log 2>/dev/null || true)"
      fi
    fi
    while IFS= read -r line; do
      line="$(trim "${line}")"
      [[ -n "${line}" ]] && recent+=("${line}")
    done <<< "${log_out}"
  fi
  if [[ ${#banned[@]} -eq 0 ]]; then
    banned_json="[]"
  else
    banned_json="$(json_array_from_args "${banned[@]}")"
  fi
  if [[ ${#recent[@]} -eq 0 ]]; then
    recent_json="[]"
  else
    recent_json="$(json_array_from_args "${recent[@]}")"
  fi
  jq -n \
    --argjson installed "$(json_bool "${installed}")" \
    --argjson service_active "$(json_bool "${service_active}")" \
    --argjson kit_jail_present "$(json_bool "${kit_jail_present}")" \
    --argjson action_configured "$(json_bool "${action_configured}")" \
    --argjson privileged_read "$(json_bool "${privileged_read}")" \
    --argjson jail_active "$(json_bool "${jail_active}")" \
    --argjson actions_ok "$(json_bool "${actions_ok}")" \
    --argjson currently_banned "${currently}" \
    --argjson total_banned "${total}" \
    --argjson banned_ips "${banned_json}" \
    --argjson recent_log "${recent_json}" \
    '{
      installed: $installed,
      service_active: $service_active,
      kit_jail_present: $kit_jail_present,
      action_configured: $action_configured,
      privileged_read: $privileged_read,
      jail_active: $jail_active,
      actions_ok: $actions_ok,
      currently_banned: $currently_banned,
      total_banned: $total_banned,
      banned_ips: $banned_ips,
      recent_log: $recent_log
    }'
}

write_security_json() {
  local dest="$1" ufw_json fail_json
  ufw_json="$(build_ufw_json)"
  fail_json="$(build_fail2ban_json)"
  jq -n --argjson ufw "${ufw_json}" --argjson fail2ban "${fail_json}" \
    '{ufw:$ufw, fail2ban:$fail2ban}' > "${dest}"
}

append_check() {
  jq -nc \
    --arg id "$1" \
    --arg label "$2" \
    --arg status "$3" \
    --arg detail "$4" \
    --argjson repairable "$5" \
    '{id:$id,label:$label,status:$status,detail:$detail,repairable:$repairable}' >> "${CHECKS_JSONL}"
}

read_peer_cert() {
  local meta=""
  if command -v timeout >/dev/null 2>&1; then
    meta="$(timeout 8 "$@" </dev/null 2>/dev/null | openssl x509 -noout -enddate -subject 2>/dev/null || true)"
    printf '%s' "${meta}"
    return 0
  fi
  local out="${WORK_DIR}/peer-cert.pem" pid i
  : > "${out}"
  "$@" </dev/null >"${out}" 2>/dev/null &
  pid=$!
  for ((i=0; i<8; i++)); do
    if ! kill -0 "${pid}" 2>/dev/null; then
      break
    fi
    sleep 1
  done
  if kill -0 "${pid}" 2>/dev/null; then
    kill "${pid}" 2>/dev/null || true
  fi
  wait "${pid}" 2>/dev/null || true
  meta="$(openssl x509 -noout -enddate -subject < "${out}" 2>/dev/null || true)"
  printf '%s' "${meta}"
}

epoch_from_openssl_date() {
  local raw="$1" epoch=""
  epoch="$(date -d "${raw}" +%s 2>/dev/null || true)"
  if [[ ! "${epoch}" =~ ^[0-9]+$ ]]; then
    epoch="$(date -j -f "%b %e %T %Y %Z" "${raw}" +%s 2>/dev/null || true)"
  fi
  if [[ ! "${epoch}" =~ ^[0-9]+$ ]]; then
    epoch="$(date -j -f "%b %d %T %Y %Z" "${raw}" +%s 2>/dev/null || true)"
  fi
  printf '%s' "${epoch}"
}

check_tls() {
  local mode cert_path key_path meta end_raw end_epoch now soon https_port domain
  mode="$(read_app_key APP_TLS_MODE)"
  [[ -z "${mode}" ]] && mode="letsencrypt"
  if [[ "${mode}" == "manual" ]]; then
    cert_path="${CONFIG_DIR}/tls/cert.pem"
    key_path="${CONFIG_DIR}/tls/key.pem"
    if [[ ! -f "${cert_path}" ]]; then
      append_check "tls_cert" "TLS certificate" "fail" "certificate missing (${cert_path})" "false"
      return 0
    fi
    if [[ ! -f "${key_path}" ]]; then
      append_check "tls_cert" "TLS certificate" "fail" "private key missing (${key_path})" "false"
      return 0
    fi
    if ! command -v openssl >/dev/null 2>&1; then
      append_check "tls_cert" "TLS certificate" "fail" "openssl is not available" "false"
      return 0
    fi
    meta="$(openssl x509 -in "${cert_path}" -noout -enddate -subject 2>/dev/null || true)"
    end_raw="$(printf '%s\n' "${meta}" | sed -n 's/^notAfter=//p' | head -1 || true)"
    end_raw="$(trim "${end_raw}")"
    if [[ -z "${end_raw}" ]]; then
      append_check "tls_cert" "TLS certificate" "fail" "could not read certificate" "false"
      return 0
    fi
    end_epoch="$(epoch_from_openssl_date "${end_raw}")"
    if [[ ! "${end_epoch}" =~ ^[0-9]+$ ]]; then
      append_check "tls_cert" "TLS certificate" "fail" "could not parse certificate expiry (${end_raw})" "false"
      return 0
    fi
    now="$(date +%s)"
    soon="$((now + 14 * 86400))"
    if [[ "${end_epoch}" -le "${now}" ]]; then
      append_check "tls_cert" "TLS certificate" "fail" "certificate expired on ${end_raw}" "false"
    elif [[ "${end_epoch}" -le "${soon}" ]]; then
      append_check "tls_cert" "TLS certificate" "warn" "certificate expires within 14 days (${end_raw})" "false"
    else
      append_check "tls_cert" "TLS certificate" "ok" "valid until ${end_raw}" "false"
    fi
    return 0
  fi
  if [[ "${mode}" == "letsencrypt" ]]; then
    https_port="$(port_or "$(read_app_key APP_HTTPS_PORT)" 443)"
    domain="$(read_app_key APP_DOMAIN)"
    if ! command -v openssl >/dev/null 2>&1; then
      append_check "tls_cert" "TLS certificate" "warn" "openssl is not available" "false"
      return 0
    fi
    local -a sclient=(openssl s_client -connect "127.0.0.1:${https_port}")
    if [[ -n "${domain}" ]]; then
      sclient+=(-servername "${domain}")
    fi
    meta="$(read_peer_cert "${sclient[@]}")"
    end_raw="$(printf '%s\n' "${meta}" | sed -n 's/^notAfter=//p' | head -1 || true)"
    end_raw="$(trim "${end_raw}")"
    # reverse-proxy accepts only x25519mlkem768, which OpenSSL < 3.5 cannot
    # negotiate. Read the certificate Caddy stored for this domain instead.
    # Caddy lowercases the domain in its storage paths.
    if [[ -z "${end_raw}" && -n "${domain}" && "${HAVE_PODMAN}" -eq 1 ]]; then
      meta="$(read_peer_cert podman exec reverse-proxy sh -c 'find /data/caddy/certificates -type f -name "$1.crt" 2>/dev/null | head -n1 | xargs -r cat' _ "$(printf '%s' "${domain}" | tr '[:upper:]' '[:lower:]')")"
      end_raw="$(printf '%s\n' "${meta}" | sed -n 's/^notAfter=//p' | head -1 || true)"
      end_raw="$(trim "${end_raw}")"
    fi
    if [[ -n "${end_raw}" ]]; then
      end_epoch="$(epoch_from_openssl_date "${end_raw}")"
      if [[ ! "${end_epoch}" =~ ^[0-9]+$ ]]; then
        append_check "tls_cert" "TLS certificate" "fail" "could not parse certificate expiry (${end_raw})" "false"
        return 0
      fi
      now="$(date +%s)"
      soon="$((now + 14 * 86400))"
      if [[ "${end_epoch}" -le "${now}" ]]; then
        append_check "tls_cert" "TLS certificate" "fail" "certificate expired on ${end_raw}" "false"
      elif [[ "${end_epoch}" -le "${soon}" ]]; then
        append_check "tls_cert" "TLS certificate" "warn" "certificate expires within 14 days (${end_raw})" "false"
      else
        append_check "tls_cert" "TLS certificate" "ok" "valid until ${end_raw}" "false"
      fi
    else
      append_check "tls_cert" "TLS certificate" "warn" "TLS endpoint 127.0.0.1:${https_port} did not present a certificate" "false"
    fi
    return 0
  fi
  append_check "tls_cert" "TLS certificate" "warn" "unsupported APP_TLS_MODE: ${mode}" "false"
}

collect_host_checks() {
  local pkg seen="|" missing="" port_start required state helper journal_reason
  local -a missing_pkgs=()
  : > "${CHECKS_JSONL}"
  load_prerequisites
  if [[ "${PREREQ_PRESENT}" -ne 1 ]]; then
    append_check "apt_packages" "Required packages" "fail" "prerequisites.conf not found" "true"
  elif ! command -v dpkg >/dev/null 2>&1; then
    append_check "apt_packages" "Required packages" "fail" "dpkg is not available" "true"
  else
    for pkg in ${APP_PREREQ_APT_PACKAGES} ${APP_PREREQ_COCKPIT_PACKAGES}; do
      [[ -z "${pkg}" ]] && continue
      case "${seen}" in
        *"|${pkg}|"*) continue ;;
      esac
      seen="${seen}${pkg}|"
      if ! dpkg -s "${pkg}" >/dev/null 2>&1; then
        missing_pkgs+=("${pkg}")
      fi
    done
    if [[ ${#missing_pkgs[@]} -eq 0 ]]; then
      append_check "apt_packages" "Required packages" "ok" "all required packages are installed" "true"
    else
      missing="$(printf '%s, ' "${missing_pkgs[@]}")"
      missing="${missing%, }"
      append_check "apt_packages" "Required packages" "fail" "missing: ${missing}" "true"
    fi
  fi

  required="${APP_PREREQ_UNPRIVILEGED_PORT_START:-80}"
  port_start="$(sysctl -n net.ipv4.ip_unprivileged_port_start 2>/dev/null || true)"
  port_start="$(trim "${port_start}")"
  if [[ "${port_start}" =~ ^[0-9]+$ && "${required}" =~ ^[0-9]+$ && "${port_start}" -le "${required}" ]]; then
    append_check "rootless_ports" "Rootless ports" "ok" "net.ipv4.ip_unprivileged_port_start=${port_start}" "true"
  else
    append_check "rootless_ports" "Rootless ports" "fail" "net.ipv4.ip_unprivileged_port_start=${port_start:-unavailable}; need <= ${required}" "true"
  fi

  if command -v loginctl >/dev/null 2>&1 && loginctl show-user "$(whoami)" -p Linger 2>/dev/null | grep -q 'yes'; then
    append_check "linger" "User linger" "ok" "Linger=yes" "true"
  else
    append_check "linger" "User linger" "fail" "Linger is not enabled" "true"
  fi

  state="$(systemctl --user is-active podman.socket 2>/dev/null || true)"
  state="$(trim "${state}")"
  if [[ "${state}" == "active" ]]; then
    append_check "podman_socket" "Podman API socket" "ok" "podman.socket is active" "true"
  else
    append_check "podman_socket" "Podman API socket" "fail" "podman.socket is ${state:-unknown}" "true"
  fi

  state="$(systemctl is-active cockpit.socket 2>/dev/null || true)"
  state="$(trim "${state}")"
  if [[ "${state}" == "active" ]]; then
    append_check "cockpit_socket" "Cockpit socket" "ok" "cockpit.socket is active" "true"
  else
    append_check "cockpit_socket" "Cockpit socket" "fail" "cockpit.socket is ${state:-unknown}" "true"
  fi

  helper="${DEPLOYMENT_DIR}/scripts/host/journald-limits-ensure.sh"
  if [[ ! -f "${helper}" ]]; then
    append_check "journald_limits" "Journald limits" "fail" "journald-limits-ensure.sh not found" "true"
  elif journal_reason="$(bash "${helper}" "${DEPLOYMENT_DIR}" --check 2>/dev/null)"; then
    append_check "journald_limits" "Journald limits" "ok" "journald drop-in matches prerequisites" "true"
  else
    journal_reason="$(trim "${journal_reason}")"
    append_check "journald_limits" "Journald limits" "fail" "${journal_reason:-journald limits do not match}" "true"
  fi

  if command -v dpkg >/dev/null 2>&1 && dpkg -s cockpit-files >/dev/null 2>&1; then
    append_check "cockpit_files" "Cockpit file browser" "ok" "cockpit-files is installed" "true"
  elif [[ -f /usr/share/cockpit/files/manifest.json || -f /usr/local/share/cockpit/files/manifest.json ]]; then
    append_check "cockpit_files" "Cockpit file browser" "ok" "cockpit-files manifest is present" "true"
  else
    append_check "cockpit_files" "Cockpit file browser" "warn" "cockpit-files is not installed" "true"
  fi

  check_tls
}

authorize_secrets() {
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
  jq -nc '{status:"error",error:"Administrator privileges (sudo) are required to view container secrets."}'
  exit 1
}

emit_secrets() {
  local pg_pass admin_user admin_pass pg_email db_pass valkey_pass fs_access fs_secret account
  authorize_secrets
  pg_pass="$(read_secret_value APP_POSTGRES_PASSWORD)"
  admin_user="$(read_secret_value APP_ADMIN_DB_USERNAME)"
  [[ -z "${admin_user}" ]] && admin_user="evidba"
  admin_pass="$(read_secret_value APP_ADMIN_DB_PASSWORD)"
  pg_email="$(read_secret_value APP_PGADMIN_EMAIL)"
  [[ -z "${pg_email}" ]] && pg_email="evidba@pgadmin.app"
  db_pass="$(read_secret_value APP_DB_PASSWORD)"
  valkey_pass="$(read_secret_value APP_VALKEY_PASSWORD)"
  fs_access="$(read_secret_value APP_FS_ACCESS_KEY)"
  fs_secret="$(read_secret_value APP_FS_SECRET_KEY)"
  account="${admin_user} (pgAdmin: ${pg_email})"
  unset SUDO_PASSWORD || true
  jq -n \
    --arg pg_pass "${pg_pass}" \
    --arg admin_pass "${admin_pass}" \
    --arg account "${account}" \
    --arg db_pass "${db_pass}" \
    --arg valkey_pass "${valkey_pass}" \
    --arg fs_access "${fs_access}" \
    --arg fs_secret "${fs_secret}" \
    '{
      status: "ok",
      secrets: [
        {
          id: "postgres_superuser",
          container: "db",
          container_label: "Database (db)",
          key: "APP_POSTGRES_PASSWORD",
          account: "postgres",
          value: $pg_pass,
          purpose: "PostgreSQL superuser (break-glass local socket / podman exec, backups, migrations)"
        },
        {
          id: "db_admin",
          container: "db",
          container_label: "Database (db) / pgAdmin",
          key: "APP_ADMIN_DB_PASSWORD",
          account: $account,
          value: $admin_pass,
          purpose: "Database administrator (DBA) for pgAdmin (port 5445) and external SQL clients"
        },
        {
          id: "db_app_service",
          container: "db",
          container_label: "Database (db)",
          key: "APP_DB_PASSWORD",
          account: "app_service",
          value: $db_pass,
          purpose: "Application service account used by backend (be) and worker to access schema app"
        },
        {
          id: "valkey_password",
          container: "state",
          container_label: "State store (state / Valkey)",
          key: "APP_VALKEY_PASSWORD",
          account: "default (requirepass)",
          value: $valkey_pass,
          purpose: "Valkey authentication password used by backend (be) and worker for sessions, caches, and event streams"
        },
        {
          id: "fs_access_key",
          container: "fs",
          container_label: "File storage (fs / SeaweedFS)",
          key: "APP_FS_ACCESS_KEY",
          account: "S3 Access Key ID",
          value: $fs_access,
          purpose: "SeaweedFS S3 API access key identifier mounted in fs_credentials and used by be and worker"
        },
        {
          id: "fs_secret_key",
          container: "fs",
          container_label: "File storage (fs / SeaweedFS)",
          key: "APP_FS_SECRET_KEY",
          account: "S3 Secret Access Key",
          value: $fs_secret,
          purpose: "SeaweedFS S3 API secret key used by be and worker to sign presigned URLs and manage bucket objects"
        }
      ]
    }'
}

emit_default() {
  local -a units=(reverse-proxy fe be db state fs worker)
  local name
  load_prerequisites
  read_runtime_ports
  collect_mem_stats
  collect_disk_stats
  if [[ "${pgadmin_enabled}" == "true" ]]; then
    units+=(pgadmin)
  fi
  : > "${CONTAINERS_JSONL}"
  for name in "${units[@]}"; do
    emit_container "${name}"
  done
  collect_host_checks
  write_security_json "${WORK_DIR}/security.json"
  jq -s '.' "${CONTAINERS_JSONL}" > "${WORK_DIR}/containers.json"
  jq -s '.' "${CHECKS_JSONL}" > "${WORK_DIR}/checks.json"
  jq -n \
    --slurpfile containers "${WORK_DIR}/containers.json" \
    --slurpfile security "${WORK_DIR}/security.json" \
    --slurpfile checks "${WORK_DIR}/checks.json" \
    '{containers:$containers[0], security:$security[0], host_checks:$checks[0]}'
}

case "${MODE}" in
  secrets)
    emit_secrets
    ;;
  privileged)
    write_security_json "${WORK_DIR}/security.json"
    jq '.' "${WORK_DIR}/security.json"
    ;;
  *)
    emit_default
    ;;
esac
