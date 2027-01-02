#!/usr/bin/env bash
#
# Version: 0.29.27
# Purpose: Generate or renew the internal PKI (ECDSA P-384 root CA, ML-DSA-87
#   service certificates) and publish it as Podman secrets.
# Deployment file: gen-internal-pki.sh
# Logic: Runs ./api --gen-internal-pki from the backend image in a throwaway
#   container without network access. The generator creates or reuses the root
#   CA in <pki_dir> and issues or renews one certificate per service. The CA
#   certificate and each service key pair are then registered as the Podman
#   secrets internal_ca_crt, internal_<svc>_crt, and internal_<svc>_key.
#   Each secret carries the SHA-256 of its content in the sha256 label, so an
#   unchanged secret is left untouched. Every created or replaced secret prints
#   "gen-internal-pki.sh: registered secret <name>" on stdout, and the last
#   line reports whether certificates were generated or reused.
#   ca.key is never registered and stays in <pki_dir> with mode 600.
#   install.sh and update phase 4 call this before services start, and
#   renew-internal-pki.sh calls it daily.
# Usage: gen-internal-pki.sh <pki_dir> <be_image> [--force]
#   --force replaces the root CA and every service certificate.
# Exit codes: 0 success; 1 bad arguments, missing podman or image, generation
#   failure, missing PKI file, hashing failure, or Podman secret failure.
#
# Changes in v0.29.27:
# - Podman secrets store the SHA-256 of their content in the sha256 label. A
#   secret whose label matches is kept; one without the label is recreated once.
# - Each created or replaced secret prints "registered secret <name>", which
#   renew-internal-pki.sh reads. The summary line counts only those secrets.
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

# Print the SHA-256 of a file.
file_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

# Number of secrets created or replaced in this run.
replaced=0

# Create or replace one Podman secret. The content digest is stored as a label
# so unchanged material is left alone; a secret without that label is replaced.
# rm + create also works on Podman releases without --replace. Running
# containers keep their copy until restart.
sync_secret() {
  local name="$1" file="$2" digest="" current=""
  digest="$(file_sha256 "${file}")" || die "failed to compute the SHA-256 of ${file}"
  [[ -n "${digest}" ]] || die "failed to compute the SHA-256 of ${file}"
  if podman secret inspect "${name}" >/dev/null 2>&1; then
    current="$(podman secret inspect --format '{{index .Spec.Labels "sha256"}}' "${name}" 2>/dev/null || true)"
    if [[ "${current}" == "${digest}" ]]; then
      return 0
    fi
    podman secret rm "${name}" >/dev/null || die "failed to remove podman secret ${name}"
  fi
  podman secret create --label "sha256=${digest}" "${name}" "${file}" >/dev/null \
    || die "failed to create podman secret ${name}"
  replaced=$((replaced + 1))
  # renew-internal-pki.sh matches "registered secret " to detect changed secrets.
  printf 'gen-internal-pki.sh: registered secret %s\n' "${name}"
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
  echo "OK: generated internal PKI certificates in ${PKI_DIR}; registered ${replaced} of ${count} podman secrets"
else
  echo "OK: reused internal PKI certificates in ${PKI_DIR}; registered ${replaced} of ${count} podman secrets"
fi
