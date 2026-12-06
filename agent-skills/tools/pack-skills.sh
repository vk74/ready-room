#!/usr/bin/env bash
# version: 0.28.18
# Package skills from skills.list into a base64-encoded tarball plus a
# per-skill sha256 manifest under agent-skills/dist/. These artifacts let
# agents with content-filtering file-write APIs install skills losslessly:
# download or paste the .b64 text, decode it, and verify integrity with the
# manifest instead of retyping scripts (which corrupts $-patterns).
# File: pack-skills.sh
#
# Changes in v0.28.18:
# - Skills are read from skills.list. Optional arguments pack only the named
#   skills and leave other dist/ artifacts in place.
# - --help / -h prints usage. Orphaned dist bundles whose skill is not in
#   skills.list are warned on stderr and are not deleted.
#
# Changes in v0.28.13:
# - Pack role-basic instead of role-auth, role-communications, and role-attachments.
# - Disable AppleDouble metadata, chmod scripts to 0755, and exclude ._* and .DS_Store.
#
# Changes in v0.28.3:
# - Packaged skills: role-communications, role-service-admin, role-service-auditor, role-work-service-requests, role-work-manual-activities, role-work-approvals, role-work-acceptances.
#
# Changes in v1.4.1:
# - Renamed skills evi-* → role-*; sync/pack targets and lib script names updated (role-auth.sh / role-request.sh / role-setup.sh).
#
# Changes in v1.4.0:
# - Replaced role-admin-products-reader with role-admin-products-auditor.
# - Added role-admin-products-specialist to the skills packaging list.
#
# Changes in v1.3.0:
# - Added role-admin-products-admin to the skills packaging list.
#
# Changes in v1.2.0:
# - Added role-admin-products-editor to the skills packaging list.
#
# Changes in v1.1.0:
# - Added role-admin-products-reader to the skills packaging list.
#
# Changes in v1.0.0:
# - Initial packaging tool: dist/<skill>.tar.gz.b64 + dist/<skill>.sha256
#   for every skill directory; rerun after any change to skill contents.
#
# Usage:
#   tools/pack-skills.sh                         # pack every skill in skills.list
#   tools/pack-skills.sh <skill> [skill ...]     # pack only those skills
#   tools/pack-skills.sh --help

set -euo pipefail

# macOS bsdtar copies AppleDouble files unless these are set.
export COPYFILE_DISABLE=1
export COPY_EXTENDED_ATTRIBUTES_DISABLE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DIST_DIR="${SKILLS_ROOT}/dist"
SKILLS=()
REQUESTED=()

die() {
  printf 'pack-skills: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: pack-skills.sh [skill ...]
       pack-skills.sh --help

Package skills listed in skills.list into dist/<skill>.tar.gz.b64 and
dist/<skill>.sha256.

With no skill arguments, every skill in skills.list is packed.
With skill arguments, each name must be listed in skills.list and only those
skills are packed. Other dist/ artifacts are left in place.

Orphaned dist/*.tar.gz.b64 and dist/*.sha256 files whose skill is not in
skills.list are printed as warnings on stderr and are not deleted.
EOF
}

# Trim leading and trailing whitespace. Prints the result with no newline.
trim_ws() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

# Read skills.list into the global SKILLS array. Blank lines and # comments
# are ignored. Names are directory names: lowercase letters, digits, hyphens.
load_skills() {
  local list="${SCRIPT_DIR}/skills.list"
  local line trimmed
  SKILLS=()
  [[ -f "$list" ]] || die "skills list not found: ${list}"
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="${line%%#*}"
    trimmed="$(trim_ws "$line")"
    [[ -z "$trimmed" ]] && continue
    case "$trimmed" in
      *[!a-z0-9-]*|-*)
        die "invalid skill name in ${list}: ${trimmed}"
        ;;
    esac
    SKILLS+=("$trimmed")
  done < "$list"
  if [[ ${#SKILLS[@]} -eq 0 ]]; then
    die "skills list is empty: ${list}"
  fi
}

# Return 0 when $1 is an entry in SKILLS.
skill_in_list() {
  local name="$1" s
  for s in ${SKILLS[@]+"${SKILLS[@]}"}; do
    [[ "$s" == "$name" ]] && return 0
  done
  return 1
}

sha256_tool() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$@"
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$@"
  else
    die "neither sha256sum nor shasum found"
  fi
}

# Warn about dist artifacts whose skill name is not in skills.list.
# Does not delete them and does not change the exit status by itself.
warn_orphans() {
  local f base name rel
  local -a orphans=()
  [[ -d "$DIST_DIR" ]] || return 0
  for f in "$DIST_DIR"/*.tar.gz.b64 "$DIST_DIR"/*.sha256; do
    [[ -f "$f" ]] || continue
    base="$(basename "$f")"
    case "$base" in
      *.tar.gz.b64) name="${base%.tar.gz.b64}" ;;
      *.sha256) name="${base%.sha256}" ;;
      *) continue ;;
    esac
    if ! skill_in_list "$name"; then
      orphans+=("dist/${base}")
    fi
  done
  if [[ ${#orphans[@]} -eq 0 ]]; then
    return 0
  fi
  printf '%s\n' ${orphans[@]+"${orphans[@]}"} | LC_ALL=C sort | while IFS= read -r rel; do
    [[ -n "$rel" ]] || continue
    printf 'pack-skills: warning: orphaned dist artifact not in skills.list: %s\n' "$rel" >&2
  done
}

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      die "unknown argument: ${arg} (expected skill names, --help, or nothing)"
      ;;
    "")
      die "empty skill name"
      ;;
    *)
      REQUESTED+=("$arg")
      ;;
  esac
done

load_skills

targets=()
if [[ ${#REQUESTED[@]} -eq 0 ]]; then
  for skill in ${SKILLS[@]+"${SKILLS[@]}"}; do
    targets+=("$skill")
  done
else
  for skill in ${REQUESTED[@]+"${REQUESTED[@]}"}; do
    if ! skill_in_list "$skill"; then
      die "skill is not in skills.list: ${skill}"
    fi
    targets+=("$skill")
  done
fi

for skill in ${targets[@]+"${targets[@]}"}; do
  [[ -d "${SKILLS_ROOT}/${skill}" ]] || die "skill directory not found: ${SKILLS_ROOT}/${skill}"
done

command -v tar >/dev/null 2>&1 || die "required command not found: tar"
command -v base64 >/dev/null 2>&1 || die "required command not found: base64"

mkdir -p "$DIST_DIR"

for skill in ${targets[@]+"${targets[@]}"}; do
  skill_dir="${SKILLS_ROOT}/${skill}"

  if [[ -d "${skill_dir}/scripts" ]]; then
    find "${skill_dir}/scripts" -type f -name '*.sh' -exec chmod 0755 {} +
  fi

  # Per-skill manifest with paths relative to the skill directory, so it can
  # be verified after installation into any host layout:
  #   cd <installed-skill-dir> && shasum -a 256 -c <skill>.sha256
  (
    cd "$skill_dir"
    find . -type f ! -name '.DS_Store' | LC_ALL=C sort | sed 's|^\./||' \
      | while IFS= read -r f; do sha256_tool "$f"; done
  ) >"${DIST_DIR}/${skill}.sha256"

  # Base64-encoded tarball of the whole skill directory. Decode with:
  #   base64 -d <skill>.tar.gz.b64 | tar xz
  (
    cd "$SKILLS_ROOT"
    tar -czf - --exclude='._*' --exclude='.DS_Store' "$skill" | base64 >"${DIST_DIR}/${skill}.tar.gz.b64"
  )

  printf 'pack-skills: packed %s -> dist/%s.tar.gz.b64 (+ %s.sha256)\n' "$skill" "$skill" "$skill"
done

warn_orphans

printf 'pack-skills: done. Commit dist/ together with skill changes.\n'
