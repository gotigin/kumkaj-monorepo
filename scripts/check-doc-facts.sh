#!/usr/bin/env bash
# Assert a short list of document/code facts. Not a prose review.
#
#   ./scripts/check-doc-facts.sh
#   ./scripts/check-doc-facts.sh --self-test
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

self_test() {
  local tmp
  tmp="$(mktemp -d)"
  mkdir -p "$tmp"
  cat >"$tmp/khaynjo-dev" <<'EOF'
case "$1" in
  *)
    DEV_BILLING=mock exec x
    ;;
esac
EOF
  if ! check_dev_billing_default "$tmp/khaynjo-dev"; then
    echo "self-test FAIL: mock default should pass" >&2
    rm -rf "$tmp"
    return 1
  fi
  cat >"$tmp/khaynjo-dev" <<'EOF'
case "$1" in
  *)
    DEV_BILLING=paddle exec x
    ;;
esac
EOF
  if check_dev_billing_default "$tmp/khaynjo-dev"; then
    echo "self-test FAIL: paddle default should fail" >&2
    rm -rf "$tmp"
    return 1
  fi
  rm -rf "$tmp"
  echo "check-doc-facts.sh --self-test PASS"
  return 0
}

check_dev_billing_default() {
  local f="${1:-$ROOT/khaynjo-dev}"
  if ! grep -qE '^[[:space:]]*DEV_BILLING=mock' "$f"; then
    echo "FAIL: $f must set DEV_BILLING=mock" >&2
    return 1
  fi
  # Any real assignment DEV_BILLING=paddle must sit in the paddle) arm only.
  # Comments mentioning paddle are ignored.
  if awk '
    /^[[:space:]]*#/ { next }
    /paddle\)/ { in_paddle=1; next }
    /^[[:space:]]*[a-z_|'-]+\)/ && !/paddle\)/ { in_paddle=0 }
    /DEV_BILLING=paddle/ && !in_paddle { bad=1 }
    END { exit bad ? 1 : 0 }
  ' "$f"; then
    return 0
  fi
  echo "FAIL: $f default path must not set DEV_BILLING=paddle" >&2
  return 1
}

check_no_live_ecs_in_dev() {
  local f
  for f in "$ROOT/khaynjo-dev" "$ROOT/scripts/dev-stack.sh"; do
    [[ -f "$f" ]] || continue
    if grep -nE 'desired-count[[:space:]]+0|aws ecs update-service' "$f" >/dev/null; then
      echo "FAIL: $f must not scale the live API (desired-count 0 / aws ecs update-service). Use services/khaynjo-cloud/scripts/aws-idle.sh only." >&2
      return 1
    fi
  done
  return 0
}

check_app_version() {
  local cargo="$ROOT/apps/khaynjo/Cargo.toml"
  local readme="$ROOT/apps/khaynjo/README.md"
  local ver name
  ver="$(awk -F\" '/^version = /{print $2; exit}' "$cargo")"
  name="$(awk -F\" '/^version_name = /{print $2; exit}' "$cargo")"
  if [[ -z "$ver" || "$ver" != "$name" ]]; then
    echo "FAIL: Cargo version ($ver) must equal version_name ($name)" >&2
    return 1
  fi
  if grep -E '\*\*[0-9]+\.[0-9]+\.[0-9]+\*\*' "$readme" | grep -qv "$ver"; then
    echo "FAIL: apps/khaynjo/README.md names a production version other than $ver" >&2
    grep -nE 'Production version|\*\*[0-9]+\.[0-9]+\.[0-9]+\*\*' "$readme" >&2 || true
    return 1
  fi
  if ! grep -q "$ver" "$readme"; then
    echo "FAIL: apps/khaynjo/README.md must mention production version $ver" >&2
    return 1
  fi
  return 0
}

check_schema_doc() {
  local store="$ROOT/apps/khaynjo/src/store.rs"
  local doc="$ROOT/apps/khaynjo/docs/DATA_COMPAT.md"
  local code_v doc_v
  code_v="$(sed -n 's/^pub const SCHEMA_VERSION: i64 = \([0-9][0-9]*\);/\1/p' "$store" | head -1)"
  doc_v="$(awk '
    /^## Current schema/ { in_s=1; next }
    in_s && /^\| \*\*[0-9]+\*\*/ {
      line=$0
      sub(/.*\*\*/, "", line)
      sub(/\*\*.*/, "", line)
      print line
      exit
    }
  ' "$doc")"
  if [[ -z "$code_v" || -z "$doc_v" ]]; then
    echo "FAIL: could not read SCHEMA_VERSION (code=$code_v doc=$doc_v)" >&2
    return 1
  fi
  if [[ "$code_v" != "$doc_v" ]]; then
    echo "FAIL: SCHEMA_VERSION in store.rs is $code_v but DATA_COMPAT Current schema says $doc_v" >&2
    return 1
  fi
  return 0
}

check_mail_smoke_offer() {
  local f="$ROOT/services/khaynjo-cloud/scripts/local-mail-smoke.sh"
  if grep -qE 'plan_id":"steady"|"steady"' "$f"; then
    echo "FAIL: $f still posts plan_id steady; use live_cloud or support_only (pricing.rs is_self_serve_offer)" >&2
    return 1
  fi
  if ! grep -qE 'live_cloud|support_only' "$f"; then
    echo "FAIL: $f must post live_cloud or support_only" >&2
    return 1
  fi
  return 0
}

if [[ "${1:-}" == "--self-test" ]]; then
  self_test
  exit $?
fi

fail=0
check_dev_billing_default || fail=1
check_no_live_ecs_in_dev || fail=1
check_app_version || fail=1
check_schema_doc || fail=1
check_mail_smoke_offer || fail=1
if [[ "$fail" -ne 0 ]]; then
  exit 1
fi
echo "check-doc-facts.sh PASS"
