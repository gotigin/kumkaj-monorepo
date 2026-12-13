#!/usr/bin/env bash
# Fail if a services/*/migrations/*.sql file changed without updating LOCK,
# or if a LOCK entry was deleted / a SQL file was removed.
#
#   ./scripts/check-migration-lock.sh
#   ./scripts/check-migration-lock.sh --self-test
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

self_test() {
  local tmp
  tmp="$(mktemp -d)"
  mkdir -p "$tmp/migrations"
  printf 'select 1;\n' >"$tmp/migrations/0001_fixture.sql"
  local h
  h="$(sha384sum "$tmp/migrations/0001_fixture.sql" | awk '{print $1}')"
  printf '%s  %s\n' "$h" "0001_fixture.sql" >"$tmp/migrations/LOCK"
  if ! ROOT="$tmp" check_one_dir "$tmp/migrations"; then
    echo "self-test FAIL: good fixture should pass" >&2
    rm -rf "$tmp"
    return 1
  fi
  printf 'select 2;\n' >"$tmp/migrations/0001_fixture.sql"
  if ROOT="$tmp" check_one_dir "$tmp/migrations"; then
    echo "self-test FAIL: flipped SQL should fail" >&2
    rm -rf "$tmp"
    return 1
  fi
  rm -rf "$tmp"
  echo "check-migration-lock.sh --self-test PASS"
  return 0
}

check_one_dir() {
  local dir="$1"
  local lock="$dir/LOCK"
  if [[ ! -f "$lock" ]]; then
    echo "FAIL: missing $lock" >&2
    return 1
  fi
  local fail=0
  local -A expected=()
  local hash name
  while read -r hash name; do
    [[ -z "${hash:-}" || -z "${name:-}" ]] && continue
    expected["$name"]="$hash"
  done < <(awk '{print $1, $2}' "$lock")

  local f base actual
  shopt -s nullglob
  for f in "$dir"/*.sql; do
    base="$(basename "$f")"
    actual="$(sha384sum "$f" | awk '{print $1}')"
    if [[ -z "${expected[$base]+x}" ]]; then
      echo "FAIL: $dir/$base is not in LOCK (add its hash in the same commit)" >&2
      fail=1
      continue
    fi
    if [[ "${expected[$base]}" != "$actual" ]]; then
      echo "FAIL: $dir/$base hash changed; update LOCK only with an intentional new migration file, never by editing applied SQL in place" >&2
      fail=1
    fi
    unset "expected[$base]"
  done
  shopt -u nullglob

  for name in "${!expected[@]}"; do
    echo "FAIL: LOCK lists $name but the SQL file is missing" >&2
    fail=1
  done
  if [[ "$fail" -ne 0 ]]; then return 1; fi; return 0
}

if [[ "${1:-}" == "--self-test" ]]; then
  self_test
  exit $?
fi

fail=0
for svc in khaynjo-cloud moklanjo-cloud kirano-cloud tabiyat-cloud; do
  dir="$ROOT/services/$svc/migrations"
  if [[ ! -d "$dir" ]]; then
    echo "FAIL: missing $dir" >&2
    fail=1
    continue
  fi
  check_one_dir "$dir" || fail=1
done
if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
echo "check-migration-lock.sh PASS"
