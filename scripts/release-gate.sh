#!/usr/bin/env bash
# Release gate (W2.7). Longer than check.sh. Not what every PR runs.
# Exits 1 if any required step is missing or fails. SKIP means FAIL.
#
#   ./scripts/release-gate.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SUMMARY="${RELEASE_GATE_SUMMARY:-$ROOT/dist/release-gate-summary.txt}"
mkdir -p "$(dirname "$SUMMARY")"
: >"$SUMMARY"
commit="$(git rev-parse HEAD)"
echo "release-gate commit=$commit" | tee -a "$SUMMARY"

fail() {
  echo "FAIL $*" | tee -a "$SUMMARY"
  echo "SUMMARY FAIL" | tee -a "$SUMMARY"
  exit 1
}

pass() {
  echo "PASS $*" | tee -a "$SUMMARY"
}

if [[ -n "$(git status --porcelain)" ]]; then
  fail "dirty working tree"
fi
branch="$(git rev-parse --abbrev-ref HEAD)"
if [[ "$branch" != "main" ]]; then
  fail "HEAD is not main (branch=$branch)"
fi

./scripts/check.sh || fail "check.sh"
pass "check.sh"

if [[ ! -x "$ROOT/scripts/throwaway-services.sh" ]]; then
  fail "scripts/throwaway-services.sh missing (W5/W2.7)"
fi

# Postgres suite + smokes: require throwaway URL shape when present.
if [[ -n "${KHAYNJO_TEST_DATABASE_URL:-}" ]]; then
  case "$KHAYNJO_TEST_DATABASE_URL" in
    *127.0.0.1*throwaway*|*localhost*throwaway*) ;;
    *) fail "KHAYNJO_TEST_DATABASE_URL must be localhost and a throwaway database name" ;;
  esac
  (
    cd services/khaynjo-cloud
    cargo test
  ) || fail "khaynjo-cloud postgres tests"
  pass "khaynjo-cloud postgres tests"
  services/khaynjo-cloud/scripts/local-smoke.sh || fail "local-smoke.sh"
  pass "local-smoke.sh"
  services/khaynjo-cloud/scripts/local-mail-smoke.sh || fail "local-mail-smoke.sh"
  pass "local-mail-smoke.sh"
else
  fail "KHAYNJO_TEST_DATABASE_URL not set for release gate postgres/smokes"
fi

# W6 app release steps — refuse skip; absent scripts fail closed.
if [[ ! -x "$ROOT/scripts/release-app-tour.sh" ]]; then
  fail "scripts/release-app-tour.sh missing (W6 writes it)"
fi
"$ROOT/scripts/release-app-tour.sh" || fail "release-app-tour.sh"
pass "release-app-tour.sh"

unset CERT_ALLOW_ANDROID_SKIP || true
export CERT_REQUIRE_ADB=1
./scripts/product-cert.sh --tier=store khaynjo || fail "product-cert store"
pass "product-cert store"

echo "SUMMARY PASS commit=$commit" | tee -a "$SUMMARY"
