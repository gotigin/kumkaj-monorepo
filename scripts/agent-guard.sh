#!/usr/bin/env bash
# Shared agent guard (W3.3). Wired from Cursor hooks / Claude settings.
#
# Modes:
#   ./scripts/agent-guard.sh refuse-shell "<command line>"
#   ./scripts/agent-guard.sh refuse-read "<path>"
#   ./scripts/agent-guard.sh session-end
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

refuse_shell() {
  local cmd="${1:-}"
  case "$cmd" in
    *firebase\ deploy*|*gcloud\ run\ deploy*|*aws\ ecs\ update-service*|*aws\ ecs\ register-task-definition*)
      echo "agent-guard: refused deploy command" >&2
      return 1
      ;;
    *git\ push\ --force*|*git\ push\ -f*|*git\ push\ origin\ main*|*git\ push\ -u\ origin\ main*)
      echo "agent-guard: refused push to main / force-push" >&2
      return 1
      ;;
  esac
  if [[ "$cmd" =~ (psql|sqlx) ]]; then
    if [[ "$cmd" =~ DATABASE_URL= ]]; then
      if ! [[ "$cmd" =~ 127\.0\.0\.1 ]] || ! [[ "$cmd" =~ throwaway ]]; then
        echo "agent-guard: refused non-throwaway database URL" >&2
        return 1
      fi
    fi
  fi
  return 0
}

refuse_read() {
  local path="${1:-}"
  case "$path" in
    *.env|*/.env|*/.env.*|*.env.production|*/.env.production)
      echo "agent-guard: refused read of env file" >&2
      return 1
      ;;
    *.jks|*.password|*/Internal/stripe|*/Internal/paddle|*Internal/stripe*|*Internal/paddle*)
      echo "agent-guard: refused read of secret material" >&2
      return 1
      ;;
  esac
  return 0
}

session_end() {
  "$ROOT/scripts/check.sh"
}

case "${1:-}" in
  refuse-shell) refuse_shell "${2:-}" ;;
  refuse-read) refuse_read "${2:-}" ;;
  session-end) session_end ;;
  *)
    echo "usage: $0 refuse-shell|refuse-read|session-end ..." >&2
    exit 2
    ;;
esac
