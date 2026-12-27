#!/usr/bin/env bash
# version: 0.29.19
# Static validator for agent-skills/: manifest parity with skills.list, bash -n,
# executable bits, vendored _lib sync, SKILL.md size and frontmatter, dist
# artifacts, and removed-token references outside changelog blocks.
# File: check-skills.sh
#
# Changes in v0.29.19:
# - Stale-token scan also rejects role-admin-app-products-specialist,
#   role.adminApp.productsSpecialist, adminApp:products:read:own,
#   adminApp:products:update:own, adminApp:products:change_owner:own, and
#   adminApp:products:manage_form:own outside changelog blocks.
#
# Changes in v0.29.18:
# - Stale-token scan also rejects adminReference:, referencePricing:,
#   role.adminReference., and role.referencePricing. outside changelog blocks.
#
# Changes in v0.28.18:
# - Initial validator. --skip-dist skips only the dist/ artifact check.
#   --help / -h prints usage. The stale-token scan skips "Changes in v" blocks
#   so historical changelog bullets are not failures.
#
# Usage:
#   tools/check-skills.sh              # run every check
#   tools/check-skills.sh --skip-dist  # skip the dist/ artifact check
#   tools/check-skills.sh --help

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DIST_DIR="${SKILLS_ROOT}/dist"
SKILLS=()
SKIP_DIST=0
FAILS=0

# Removed tokens. This file is excluded from the stale scan because it names
# them here and in --help. Literal dots use [.] so awk -v does not strip
# backslash escapes.
STALE_RE='role-attachments|role-communications|role-service-admin|role-service-auditor|service:requests:read:all|service:requests:update:all|service:requests:delete:all|role[.]service[.]|kb-history-list[.]sh|adminReference:|referencePricing:|role[.]adminReference[.]|role[.]referencePricing[.]|role-admin-app-products-specialist|role[.]adminApp[.]productsSpecialist|adminApp:products:read:own|adminApp:products:update:own|adminApp:products:change_owner:own|adminApp:products:manage_form:own'

die() {
  printf 'check-skills: %s\n' "$*" >&2
  exit 1
}

fail() {
  printf 'check-skills: %s\n' "$*" >&2
  FAILS=$((FAILS + 1))
}

usage() {
  cat <<'EOF'
Usage: check-skills.sh [--skip-dist]
       check-skills.sh --help

Static checks for agent-skills/. Exits 0 only when every check passes.
Failures are printed to stderr.

Checks:
  manifest     every role-* directory with SKILL.md is in tools/skills.list,
               and every skills.list entry is a directory with SKILL.md
  syntax       bash -n on every *.sh under tools/ and under role-*/scripts/
               (including scripts/_lib/)
  executable   every *.sh under role-*/scripts/ is executable
  sync         tools/sync-lib.sh --check (vendored _lib matches role-basic)
  SKILL.md     each listed skill is at most 500 lines and its YAML frontmatter
               has name matching the directory, last_release, and compatibility
  dist         every dist/*.tar.gz.b64 and dist/*.sha256 belongs to a listed
               skill, and every listed skill has both artifacts
               (--skip-dist skips only this check)
  stale        active *.md, *.sh, and tools/skills.list must not mention
               removed tokens outside "Changes in v" changelog blocks:
               role-attachments, role-communications, role-service-admin,
               role-service-auditor, service:requests:read:all,
               service:requests:update:all, service:requests:delete:all,
               role.service., kb-history-list.sh, adminReference:,
               referencePricing:, role.adminReference., role.referencePricing.,
               role-admin-app-products-specialist, role.adminApp.productsSpecialist,
               adminApp:products:read:own, adminApp:products:update:own,
               adminApp:products:change_owner:own, adminApp:products:manage_form:own.
               dist/ and CHANGELOG files are not scanned. This script is not
               scanned, because it names those tokens as the search list.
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

# Path relative to agent-skills/, or the original path when it is outside.
relpath() {
  case "$1" in
    "$SKILLS_ROOT"/*) printf '%s' "${1#"$SKILLS_ROOT"/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

# Every *.sh under tools/ and under role-*/scripts/ (including _lib/).
list_shell_scripts() {
  local d
  find "${SCRIPT_DIR}" -type f -name '*.sh'
  for d in "${SKILLS_ROOT}"/role-*; do
    [[ -d "${d}/scripts" ]] || continue
    find "${d}/scripts" -type f -name '*.sh'
  done
}

# Every *.sh under role-*/scripts/ (including _lib/). Tools are not included.
list_skill_shell_scripts() {
  local d
  for d in "${SKILLS_ROOT}"/role-*; do
    [[ -d "${d}/scripts" ]] || continue
    find "${d}/scripts" -type f -name '*.sh'
  done
}

check_manifest() {
  local d name skill
  for d in "${SKILLS_ROOT}"/role-*; do
    [[ -d "$d" ]] || continue
    [[ -f "${d}/SKILL.md" ]] || continue
    name="$(basename "$d")"
    if ! skill_in_list "$name"; then
      fail "manifest: ${name}/ has SKILL.md but is not in skills.list"
    fi
  done
  for skill in ${SKILLS[@]+"${SKILLS[@]}"}; do
    if [[ ! -d "${SKILLS_ROOT}/${skill}" ]]; then
      fail "manifest: skills.list entry ${skill} has no directory"
    elif [[ ! -f "${SKILLS_ROOT}/${skill}/SKILL.md" ]]; then
      fail "manifest: skills.list entry ${skill} has no SKILL.md"
    fi
  done
}

check_syntax() {
  local f err rel
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    rel="$(relpath "$f")"
    if ! err="$(bash -n "$f" 2>&1)"; then
      fail "syntax: bash -n failed for ${rel}"
      if [[ -n "$err" ]]; then
        printf '%s\n' "$err" >&2
      fi
    fi
  done < <(list_shell_scripts | LC_ALL=C sort)
}

check_executable() {
  local f rel
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    [[ -x "$f" ]] && continue
    rel="$(relpath "$f")"
    fail "executable: ${rel} is not executable"
  done < <(list_skill_shell_scripts | LC_ALL=C sort)
}

check_sync() {
  if [[ ! -f "${SCRIPT_DIR}/sync-lib.sh" ]]; then
    fail "sync: tools/sync-lib.sh is missing"
    return
  fi
  if ! bash "${SCRIPT_DIR}/sync-lib.sh" --check; then
    fail "sync: vendored _lib is out of sync (sync-lib.sh --check failed)"
  fi
}

# YAML frontmatter between the first pair of --- lines. Exits 2 on a problem
# and prints one reason per line. skill is the directory name.
FRONTMATTER_AWK=$(cat <<'AWK'
function strip_quotes(s, c1, c2, n) {
  gsub(/\r/, "", s)
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
  n = length(s)
  if (n >= 2) {
    c1 = substr(s, 1, 1)
    c2 = substr(s, n, 1)
    if ((c1 == "\"" && c2 == "\"") || (c1 == "\047" && c2 == "\047")) {
      s = substr(s, 2, n - 2)
    }
  }
  return s
}
BEGIN { state = 0; name_ok = 0; rel_ok = 0; comp_ok = 0 }
state == 0 && /^---[[:space:]]*$/ { state = 1; next }
state == 1 && /^---[[:space:]]*$/ { state = 2; next }
state == 1 && /^name:[[:space:]]*/ {
  val = $0
  sub(/^name:[[:space:]]*/, "", val)
  if (strip_quotes(val) == skill) name_ok = 1
  next
}
state == 1 && /^last_release:/ { rel_ok = 1; next }
state == 1 && /^compatibility:/ { comp_ok = 1; next }
END {
  n = 0
  if (state == 0) {
    print "missing YAML frontmatter"
    exit 2
  }
  if (state == 1) {
    print "unterminated YAML frontmatter"
    exit 2
  }
  if (!name_ok) {
    print "frontmatter name does not match directory (expected " skill ")"
    n = 1
  }
  if (!rel_ok) {
    print "frontmatter missing last_release"
    n = 1
  }
  if (!comp_ok) {
    print "frontmatter missing compatibility"
    n = 1
  }
  if (n) exit 2
  exit 0
}
AWK
)

check_skill_docs() {
  local skill file rel lines msg line
  for skill in ${SKILLS[@]+"${SKILLS[@]}"}; do
    file="${SKILLS_ROOT}/${skill}/SKILL.md"
    [[ -f "$file" ]] || continue
    rel="$(relpath "$file")"
    lines="$(wc -l < "$file" | tr -d '[:space:]')"
    case "$lines" in
      ''|*[!0-9]*)
        fail "SKILL.md: ${rel}: could not count lines"
        continue
        ;;
    esac
    if [[ "$lines" -gt 500 ]]; then
      fail "SKILL.md: ${rel} has ${lines} lines (limit 500)"
    fi
    if ! msg="$(awk -v skill="$skill" "$FRONTMATTER_AWK" "$file" 2>&1)"; then
      if [[ -z "$msg" ]]; then
        fail "SKILL.md: ${rel}: frontmatter check failed"
      else
        while IFS= read -r line; do
          [[ -n "$line" ]] || continue
          fail "SKILL.md: ${rel}: ${line}"
        done < <(printf '%s\n' "$msg")
      fi
    fi
  done
}

check_dist() {
  local f base name
  if [[ ! -d "$DIST_DIR" ]]; then
    fail "dist: directory is missing: agent-skills/dist"
  else
    for f in "$DIST_DIR"/*.tar.gz.b64 "$DIST_DIR"/*.sha256; do
      [[ -f "$f" ]] || continue
      base="$(basename "$f")"
      case "$base" in
        *.tar.gz.b64) name="${base%.tar.gz.b64}" ;;
        *.sha256) name="${base%.sha256}" ;;
        *) continue ;;
      esac
      if ! skill_in_list "$name"; then
        fail "dist: orphaned artifact not in skills.list: dist/${base}"
      fi
    done
  fi
  for name in ${SKILLS[@]+"${SKILLS[@]}"}; do
    if [[ ! -f "${DIST_DIR}/${name}.tar.gz.b64" ]]; then
      fail "dist: missing dist/${name}.tar.gz.b64"
    fi
    if [[ ! -f "${DIST_DIR}/${name}.sha256" ]]; then
      fail "dist: missing dist/${name}.sha256"
    fi
  done
}

# Print filename:line:text for stale tokens that sit outside a changelog block.
# A block starts at "Changes in v<digit>" and continues across blank lines,
# "-" bullets (markdown or "# -" shell), and indented wrap lines. It ends at
# the next live line, which is scanned. "-->" closes an HTML comment header
# and is not itself scanned. in_changes is reset at the first line of each file.
STALE_AWK=$(cat <<'AWK'
function is_changes_header(line) { return (line ~ /Changes in v[0-9]/) }
function is_blankish(line) {
  return (line ~ /^[[:space:]]*$/ || line ~ /^[[:space:]]*#[[:space:]]*$/)
}
function is_bullet(line) {
  return (line ~ /^[[:space:]]*-[[:space:]]/ || line ~ /^[[:space:]]*#[[:space:]]*-[[:space:]]/)
}
function is_continuation(line) {
  # Markdown wrap starts with whitespace. A shell wrap is "#" plus at least
  # two spaces. "# Usage:" has one space and ends the block.
  return (line ~ /^[[:space:]]+[^[:space:]]/ || line ~ /^[[:space:]]*#[[:space:]]{2,}[^[:space:]]/)
}
function is_closer(line) { return (line ~ /^[[:space:]]*-->[[:space:]]*$/) }
BEGIN { in_changes = 0 }
FNR == 1 { in_changes = 0 }
{
  if (is_changes_header($0)) {
    in_changes = 1
    next
  }
  if (in_changes) {
    if (is_blankish($0) || is_bullet($0) || is_continuation($0)) next
    if (is_closer($0)) {
      in_changes = 0
      next
    }
    in_changes = 0
  }
  if ($0 ~ stale_re) {
    printf "%s:%d:%s\n", FILENAME, FNR, $0
  }
}
AWK
)

check_stale() {
  local f rel hits
  local -a files=()
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    [[ "$f" == "${SCRIPT_DIR}/check-skills.sh" ]] && continue
    files+=("$(relpath "$f")")
  done < <(find "$SKILLS_ROOT" \
      \( -path "$DIST_DIR" -o -path "${DIST_DIR}/*" \) -prune -o \
      -type f \( -name '*.md' -o -name '*.sh' -o -name 'skills.list' \) \
      ! -name 'CHANGELOG' ! -name 'CHANGELOG.md' ! -name 'CHANGELOG.*' \
      -print | LC_ALL=C sort)
  if [[ ${#files[@]} -eq 0 ]]; then
    fail "stale: no documentation or scripts found to scan"
    return
  fi
  if ! hits="$(cd "$SKILLS_ROOT" && awk -v stale_re="$STALE_RE" "$STALE_AWK" ${files[@]+"${files[@]}"})"; then
    fail "stale: scan failed"
    if [[ -n "$hits" ]]; then
      printf '%s\n' "$hits" >&2
    fi
    return
  fi
  if [[ -n "$hits" ]]; then
    while IFS= read -r rel; do
      [[ -n "$rel" ]] || continue
      fail "stale reference: agent-skills/${rel}"
    done < <(printf '%s\n' "$hits")
  fi
}

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      usage
      exit 0
      ;;
    --skip-dist)
      SKIP_DIST=1
      ;;
    *)
      die "unknown argument: ${arg} (expected --skip-dist, --help, or nothing)"
      ;;
  esac
done

load_skills
check_manifest
check_syntax
check_executable
check_sync
check_skill_docs
if [[ "$SKIP_DIST" -eq 0 ]]; then
  check_dist
else
  printf 'check-skills: skipped dist/ artifact check (--skip-dist)\n'
fi
check_stale

if [[ "$FAILS" -eq 0 ]]; then
  printf 'check-skills: all checks passed\n'
  exit 0
fi
printf 'check-skills: %s check(s) failed\n' "$FAILS" >&2
exit 1
