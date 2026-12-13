#!/usr/bin/env bash
# Fail when English copy changes but packs were not updated in the same change,
# unless the key is listed in FRESHNESS.report (known debt).
#
# English source is locale.rs (app: fn en match; site: pub const EN).
# Lock: translations/FRESHNESS.lock  (key<TAB>sha384 of English text)
# Report: translations/FRESHNESS.report (lines: stale<TAB>key<TAB>reason)
#
#   ./scripts/check-translation-freshness.sh
#   ./scripts/check-translation-freshness.sh --self-test
#   ./scripts/check-translation-freshness.sh --write-locks   # refresh locks from current EN
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

extract_en_app() {
  local locale="$1"
  gawk '
    /^fn en\(key: &str\) -> String \{/ { in_en=1; next }
    in_en && /^\}/ { exit }
    in_en && match($0, /^[[:space:]]*"([^"]+)"[[:space:]]*=>[[:space:]]*"((\\.|[^"\\])*)"/, m) {
      print m[1] "\t" m[2]
    }
  ' "$locale"
}

extract_en_site() {
  local locale="$1"
  gawk '
    /^pub const EN: &\[\(&str, &str\)\] = &\[/ { in_en=1; next }
    in_en && /^\];/ { exit }
    in_en && match($0, /^[[:space:]]*\("([a-z0-9_]+)", "((\\.|[^"\\])*)"\),[[:space:]]*$/, m) {
      print m[1] "\t" m[2]
    }
  ' "$locale"
}

hash_text() {
  printf '%s' "$1" | sha384sum | awk '{print $1}'
}

write_lock_from_pairs() {
  local out="$1"
  : >"$out"
  while IFS=$'\t' read -r key text; do
    [[ -z "$key" ]] && continue
    printf '%s\t%s\n' "$key" "$(hash_text "$text")" >>"$out"
  done
}

load_report_keys() {
  local report="$1"
  REPORT_KEYS=()
  [[ -f "$report" ]] || return 0
  while IFS=$'\t' read -r kind key _rest; do
    [[ "$kind" == "stale" && -n "$key" ]] || continue
    REPORT_KEYS+=("$key")
  done <"$report"
}

in_report() {
  local k="$1" x
  for x in "${REPORT_KEYS[@]:-}"; do
    [[ "$x" == "$k" ]] && return 0
  done
  return 1
}

packs_changed_for() {
  local dir="$1"
  # Any non-lock/report .tsv change in this pack dir counts as "translations updated".
  if [[ -n "${CHANGED_FILES:-}" ]]; then
    printf '%s\n' $CHANGED_FILES | grep -qE "^${dir}/.+\.tsv$" && return 0
    return 1
  fi
  # Local full check: treat as changed only if working tree dirty for packs.
  if git -C "$ROOT" status --porcelain -- "$dir"/*.tsv 2>/dev/null | grep -q .; then
    return 0
  fi
  return 1
}

check_scope() {
  local label="$1" locale="$2" mode="$3" tr_dir="$4"
  local lock="$tr_dir/FRESHNESS.lock"
  local report="$tr_dir/FRESHNESS.report"
  local fail=0
  local tmp_pairs
  tmp_pairs="$(mktemp)"

  if [[ "$mode" == "app" ]]; then
    extract_en_app "$locale" >"$tmp_pairs"
  else
    extract_en_site "$locale" >"$tmp_pairs"
  fi

  if [[ ! -s "$tmp_pairs" ]]; then
    echo "FAIL: $label extracted 0 English keys from $locale" >&2
    rm -f "$tmp_pairs"
    return 1
  fi

  if [[ ! -f "$lock" ]]; then
    echo "FAIL: missing $lock — run with --write-locks once and commit" >&2
    rm -f "$tmp_pairs"
    return 1
  fi

  load_report_keys "$report"

  declare -A locked=()
  local k h
  while IFS=$'\t' read -r k h; do
    [[ -n "$k" ]] || continue
    locked["$k"]="$h"
  done <"$lock"

  local text cur
  while IFS=$'\t' read -r k text; do
    [[ -n "$k" ]] || continue
    cur="$(hash_text "$text")"
    if [[ -z "${locked[$k]+x}" ]]; then
      # New key: must update lock in same change (lock file dirty/changed) or fail.
      if ! printf '%s\n' ${CHANGED_FILES:-} | grep -q "$lock"; then
        if ! in_report "$k"; then
          echo "FAIL: $label new key $k missing from FRESHNESS.lock" >&2
          fail=1
        fi
      fi
      continue
    fi
    if [[ "${locked[$k]}" != "$cur" ]]; then
      if in_report "$k"; then
        continue
      fi
      if packs_changed_for "$tr_dir"; then
        continue
      fi
      echo "FAIL: $label English changed for $k but packs/lock were not updated (and key not in FRESHNESS.report)" >&2
      fail=1
    fi
  done <"$tmp_pairs"

  rm -f "$tmp_pairs"
  return "$fail"
}

self_test() {
  local tmp
  tmp="$(mktemp -d)"
  mkdir -p "$tmp/translations"
  cat >"$tmp/locale.rs" <<'EOF'
pub const EN: &[(&str, &str)] = &[
    ("hello", "Hello"),
];
EOF
  printf 'hello\t%s\n' "$(hash_text Hello)" >"$tmp/translations/FRESHNESS.lock"
  : >"$tmp/translations/FRESHNESS.report"
  ROOT="$tmp"
  if ! check_scope fixture "$tmp/locale.rs" site "$tmp/translations"; then
    echo "self-test FAIL: matching lock should pass" >&2
    rm -rf "$tmp"
    return 1
  fi
  cat >"$tmp/locale.rs" <<'EOF'
pub const EN: &[(&str, &str)] = &[
    ("hello", "Hello world"),
];
EOF
  if check_scope fixture "$tmp/locale.rs" site "$tmp/translations"; then
    echo "self-test FAIL: changed English should fail" >&2
    rm -rf "$tmp"
    return 1
  fi
  printf 'stale\thello\tdebt\n' >"$tmp/translations/FRESHNESS.report"
  if ! check_scope fixture "$tmp/locale.rs" site "$tmp/translations"; then
    echo "self-test FAIL: report should allow known debt" >&2
    rm -rf "$tmp"
    return 1
  fi
  rm -rf "$tmp"
  echo "check-translation-freshness.sh --self-test PASS"
  return 0
}

write_locks() {
  extract_en_app "$ROOT/apps/khaynjo/src/locale.rs" | write_lock_from_pairs "$ROOT/apps/khaynjo/translations/FRESHNESS.lock"
  extract_en_site "$ROOT/sites/khaynjo/src/locale.rs" | write_lock_from_pairs "$ROOT/sites/khaynjo/translations/FRESHNESS.lock"
  echo "wrote apps/khaynjo/translations/FRESHNESS.lock ($(wc -l <"$ROOT/apps/khaynjo/translations/FRESHNESS.lock") keys)"
  echo "wrote sites/khaynjo/translations/FRESHNESS.lock ($(wc -l <"$ROOT/sites/khaynjo/translations/FRESHNESS.lock") keys)"
}

case "${1:-}" in
  --self-test) self_test; exit $? ;;
  --write-locks) write_locks; exit 0 ;;
esac

# Changed files for PR context (optional).
if [[ -n "${GITHUB_BASE_REF:-}" ]]; then
  CHANGED_FILES="$(git -C "$ROOT" diff --name-only "origin/${GITHUB_BASE_REF}...HEAD" 2>/dev/null || true)"
elif git -C "$ROOT" rev-parse origin/main >/dev/null 2>&1; then
  CHANGED_FILES="$(git -C "$ROOT" diff --name-only "origin/main...HEAD" 2>/dev/null || true)"
else
  CHANGED_FILES=""
fi
export CHANGED_FILES

fail=0
check_scope "apps/khaynjo" "$ROOT/apps/khaynjo/src/locale.rs" app "$ROOT/apps/khaynjo/translations" || fail=1
check_scope "sites/khaynjo" "$ROOT/sites/khaynjo/src/locale.rs" site "$ROOT/sites/khaynjo/translations" || fail=1
if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
echo "check-translation-freshness.sh PASS"
