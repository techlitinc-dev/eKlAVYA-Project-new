#!/usr/bin/env bash
# Roll back a Compose deployment to a previously recorded healthy image tag.
set -euo pipefail

TARGET=""
TO_VERSION=""
while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="${2:-}"; shift 2 ;;
    --to) TO_VERSION="${2:-}"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="${EKLAVYA_DEPLOY_STATE_DIR:-$ROOT/artifacts/deploy}"
CURRENT_FILE="$STATE_DIR/${TARGET}_current_version"

if [ -z "$TO_VERSION" ] && [ -n "$TARGET" ]; then
  TO_VERSION="$(cat "$STATE_DIR/${TARGET}_previous_version" 2>/dev/null || true)"
fi
if [ -z "$TARGET" ] || [ -z "$TO_VERSION" ]; then
  echo "Usage: $0 --target staging|production [--to <image-tag>]" >&2
  exit 2
fi
if [ "$TARGET" = "production" ] && [ "${ALLOW_PRODUCTION_DEPLOY:-}" != "I_APPROVE_PRODUCTION" ]; then
  echo "Refusing production rollback without ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION." >&2
  exit 1
fi

export RELEASE_VERSION="$TO_VERSION"
export ENVIRONMENT="$TARGET"
docker compose -f "$ROOT/docker-compose.yml" up -d backend frontend
printf '%s\n' "$TO_VERSION" > "$CURRENT_FILE"
echo "Rolled back $TARGET to $TO_VERSION."
