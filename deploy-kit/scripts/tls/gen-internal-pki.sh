#!/usr/bin/env bash
#
# Version: 0.29.26
# Purpose: Generate or renew the internal PKI (ECDSA P-384 root CA, ML-DSA-87
#   service certificates) and publish it as Podman secrets.
# Deployment file: gen-internal-pki.sh
# Logic: Runs ./api --gen-internal-pki from the backend image in a throwaway
#   container without network access. The generator creates or reuses the root
#   CA in <pki_dir> and issues or renews one certificate per service. The CA
#   certificate and each service key pair are then registered as the Podman
#   secrets internal_ca_crt, internal_<svc>_crt, and internal_<svc>_key.
#   ca.key is never registered and stays in <pki_dir> with mode 600.
#   install.sh and update phase 4 call this before services start.
# Usage: gen-internal-pki.sh <pki_dir> <be_image> [--force]
#   --force replaces the root CA and every service certificate.
# Exit codes: 0 success; 1 bad arguments, missing podman or image, generation
#   failure, missing PKI file, or Podman secret failure.
#
# Changes in v0.29.26:
# - Initial internal PKI generator wrapper with --force and Podman secret registration.
#

set -euo pipefail

USAGE="usage: gen-internal-pki.sh <pki_dir> <be_image> [--force]"

# Keep in sync with DefaultInternalPKIServices in the backend, the secret
# mounts in quadlet-templates/, uninstall.sh, and install.sh.
SERVICES="db state fs be worker reverse-proxy pgadmin"

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

[[ $# -ge 2 && $# -le 3 && -n "${1:-}" && -n "${2:-}" ]] || die "${USAGE}"
PKI_DIR="$1"
BE_IMAGE="$2"
FORCE_FLAG=""
if [[ $# -eq 3 ]]; then
  [[ "$3" == "--force" ]] || die "${USAGE}"
  FORCE_FLAG="--pki-force"
fi

command -v podman >/dev/null 2>&1 || die "podman not found."
podman image exists "${BE_IMAGE}" || die "backend image is not available locally: ${BE_IMAGE}"

# Create or replace one Podman secret. rm + create also works on Podman
# releases without --replace. Running containers keep their copy until restart.
sync_secret() {
  local name="$1" file="$2"
  if podman secret inspect "${name}" >/dev/null 2>&1; then
    podman secret rm "${name}" >/dev/null || die "failed to remove podman secret ${name}"
  fi
  podman secret create "${name}" "${file}" >/dev/null || die "failed to create podman secret ${name}"
}

(umask 077 && mkdir -p "${PKI_DIR}")
chmod 700 "${PKI_DIR}"
# Podman treats a relative bind source as a named volume.
PKI_DIR="$(cd "${PKI_DIR}" && pwd)"

# The image runs as an unprivileged user. Container root maps to the calling
# user under rootless Podman, so the 0600 keys stay readable on the host.
result="$(podman run --rm --network=none --pull=never --user 0:0 \
  -v "${PKI_DIR}:/pki:Z" "${BE_IMAGE}" \
  ./api --gen-internal-pki --pki-out-dir /pki ${FORCE_FLAG:+"${FORCE_FLAG}"} </dev/null)" \
  || die "internal PKI generation failed"

# Check the whole set before any secret is replaced.
for name in ca ${SERVICES}; do
  for ext in crt key; do
    [[ -s "${PKI_DIR}/${name}.${ext}" && -r "${PKI_DIR}/${name}.${ext}" ]] \
      || die "internal PKI file is missing or unreadable: ${PKI_DIR}/${name}.${ext}"
  done
  chmod 600 "${PKI_DIR}/${name}.key"
done

sync_secret internal_ca_crt "${PKI_DIR}/ca.crt"
count=1
for svc in ${SERVICES}; do
  prefix="internal_${svc//-/_}"
  sync_secret "${prefix}_crt" "${PKI_DIR}/${svc}.crt"
  sync_secret "${prefix}_key" "${PKI_DIR}/${svc}.key"
  count=$((count + 2))
done

if [[ "${result}" == *'"changed":true'* ]]; then
  echo "OK: generated internal PKI certificates in ${PKI_DIR}; registered ${count} podman secrets"
else
  echo "OK: reused internal PKI certificates in ${PKI_DIR}; registered ${count} podman secrets"
fi
