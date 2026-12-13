#!/usr/bin/env bash
# Pull-request / agent gate. Exit 0 only when every step exits 0.
# Release device/Docker work is scripts/release-gate.sh, not this file.
#
#   ./scripts/check.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PASS=0
FAIL=0

step() {
  local name="$1"
  shift
  echo "==> $name"
  if "$@"; then
    echo "PASS $name"
    PASS=$((PASS + 1))
  else
    echo "FAIL $name"
    FAIL=$((FAIL + 1))
    echo "SUMMARY FAIL ($PASS passed before failure)"
    exit 1
  fi
}

changed_files() {
  if [[ -n "${GITHUB_BASE_REF:-}" ]]; then
    git diff --name-only "origin/${GITHUB_BASE_REF}...HEAD" 2>/dev/null || true
  elif git rev-parse --verify origin/main >/dev/null 2>&1; then
    git diff --name-only "origin/main...HEAD" 2>/dev/null || true
  else
    git diff --name-only HEAD 2>/dev/null || true
  fi
}

CHANGED="$(changed_files)"
path_changed() {
  local pat="$1"
  printf '%s\n' "$CHANGED" | grep -qE "$pat"
}

# On push to main / empty diff, run the full Khaynjo surface.
FULL=0
if [[ -z "$CHANGED" ]] || [[ "${GITHUB_REF:-}" == "refs/heads/main" ]]; then
  FULL=1
fi

step "bash -n tracked scripts" bash -c '
  fail=0
  while IFS= read -r f; do
    if ! bash -n "$f"; then
      echo "syntax error: $f" >&2
      fail=1
    fi
  done < <(git ls-files "*.sh")
  exit "$fail"
'

step "migration-lock self-test" "$ROOT/scripts/check-migration-lock.sh" --self-test
step "migration-lock" "$ROOT/scripts/check-migration-lock.sh"
step "doc-facts self-test" "$ROOT/scripts/check-doc-facts.sh" --self-test
step "doc-facts" "$ROOT/scripts/check-doc-facts.sh"
step "translation-freshness self-test" "$ROOT/scripts/check-translation-freshness.sh" --self-test
step "translation-freshness" "$ROOT/scripts/check-translation-freshness.sh"
step "dev-prod-split" "$ROOT/scripts/check-dev-prod-split.sh"

step "lock-guards khaynjo" "$ROOT/apps/khaynjo/scripts/check-lock-guards.sh"
if [[ "$FULL" -eq 1 ]] || path_changed '^apps/moklanjo/'; then
  step "lock-guards moklanjo" "$ROOT/apps/moklanjo/scripts/check-lock-guards.sh"
fi
if [[ "$FULL" -eq 1 ]] || path_changed '^apps/kirano/'; then
  step "lock-guards kirano" "$ROOT/apps/kirano/scripts/check-lock-guards.sh"
fi
if [[ "$FULL" -eq 1 ]] || path_changed '^apps/tabiyat/'; then
  step "lock-guards tabiyat" "$ROOT/apps/tabiyat/scripts/check-lock-guards.sh"
fi

bundle_fresh() {
  local site="$1"
  (
    cd "$ROOT/sites/$site"
    if [[ ! -d node_modules/firebase ]]; then
      npm install
    fi
    npm run build
  )
  git diff --exit-code -- "sites/$site/static/js"
}

step "khaynjo-cloud offline tests" bash -c '
  cd services/khaynjo-cloud
  cargo test --offline
'
if path_changed '^services/moklanjo-cloud/'; then
  step "moklanjo-cloud offline tests" bash -c 'cd services/moklanjo-cloud && cargo test --offline'
fi
if path_changed '^services/kirano-cloud/'; then
  step "kirano-cloud offline tests" bash -c 'cd services/kirano-cloud && cargo test --offline'
fi
if path_changed '^services/tabiyat-cloud/'; then
  step "tabiyat-cloud offline tests" bash -c 'cd services/tabiyat-cloud && cargo test --offline'
fi

# Makepad-heavy steps (app/site/bundle) — opt-in until CI Makepad cache is proven.
# Set CHECK_FULL=1 locally or in the workflow when ready to require them.
if [[ "${CHECK_FULL:-0}" == "1" ]]; then
  if [[ "$FULL" -eq 1 ]] || path_changed '^sites/khaynjo/'; then
    step "bundle-freshness khaynjo" bundle_fresh khaynjo
  fi
  if path_changed '^sites/moklanjo/'; then
    step "bundle-freshness moklanjo" bundle_fresh moklanjo
  fi
  if path_changed '^sites/kirano/'; then
    step "bundle-freshness kirano" bundle_fresh kirano
  fi
  if path_changed '^sites/tabiyat/'; then
    step "bundle-freshness tabiyat" bundle_fresh tabiyat
  fi
  if path_changed '^sites/kumkaj/'; then
    step "bundle-freshness kumkaj" bundle_fresh kumkaj
  fi
  if [[ ! -d "$ROOT/vendor/makepad/widgets" ]]; then
    step "setup-makepad" "$ROOT/scripts/setup-makepad.sh"
  fi
  step "khaynjo app tests (never-print)" "$ROOT/scripts/check-tests-never-print.sh" khaynjo
  if [[ "$FULL" -eq 1 ]] || path_changed '^sites/khaynjo/'; then
    step "khaynjo-site tests" cargo test -p khaynjo-site
  fi
else
  echo "==> makepad-heavy steps skipped (set CHECK_FULL=1 to require)"
fi

echo "SUMMARY PASS ($PASS steps)"
