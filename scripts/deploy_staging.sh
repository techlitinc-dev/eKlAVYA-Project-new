#!/usr/bin/env bash
# Health-gated staging/production rollout with automatic readiness rollback.
# Never deploys to production without --target production AND
# ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION in the environment.
set -euo pipefail

TARGET=""
VERSION=""
while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="${2:-}"; shift 2 ;;
    --version) VERSION="${2:-}"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$TARGET" ] || [ -z "$VERSION" ]; then
  echo "Usage: $0 --target staging|production --version <image-tag>" >&2
  exit 2
fi
if [ "$TARGET" = "production" ] && [ "${ALLOW_PRODUCTION_DEPLOY:-}" != "I_APPROVE_PRODUCTION" ]; then
  echo "Refusing production deploy: set ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION after release sign-off." >&2
  exit 1
fi
if [ "$TARGET" != "staging" ] && [ "$TARGET" != "production" ]; then
  echo "Invalid target: $TARGET" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATE_DIR="${EKLAVYA_DEPLOY_STATE_DIR:-$ROOT/artifacts/deploy}"
mkdir -p "$STATE_DIR"
PREVIOUS_FILE="$STATE_DIR/${TARGET}_previous_version"
CURRENT_FILE="$STATE_DIR/${TARGET}_current_version"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8080/ready}"

PREVIOUS_VERSION="$(cat "$CURRENT_FILE" 2>/dev/null || true)"
[ -n "$PREVIOUS_VERSION" ] && printf '%s\n' "$PREVIOUS_VERSION" > "$PREVIOUS_FILE"

echo "Deploying $TARGET candidate $VERSION (previous: ${PREVIOUS_VERSION:-none})"
export RELEASE_VERSION="$VERSION"
export ENVIRONMENT="$TARGET"

docker compose -f "$ROOT/docker-compose.yml" pull 2>/dev/null || true
docker compose -f "$ROOT/docker-compose.yml" up -d --build backend frontend

ready=0
for _ in $(seq 1 30); do
  if curl -fsS "$HEALTH_URL" >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 2
done

if [ "$ready" -ne 1 ]; then
  echo "Readiness check failed for $VERSION — rolling back to ${PREVIOUS_VERSION:-previous}." >&2
  if [ -n "$PREVIOUS_VERSION" ]; then
    "$ROOT/scripts/rollback.sh" --target "$TARGET" --to "$PREVIOUS_VERSION"
  fi
  exit 1
fi

printf '%s\n' "$VERSION" > "$CURRENT_FILE"
echo "Deploy $VERSION healthy on $TARGET."
