#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/../.."
case "${1:-}" in
  dev) export DEPLOY_ENV=dev APP_PORT=8071; expected_runner=kornilov-dev ;;
  prod) export DEPLOY_ENV=prod APP_PORT=8072; expected_runner=kornilov-deploy ;;
  *) echo 'Usage: bash lab7/scripts/deploy.sh dev|prod' >&2; exit 2 ;;
esac
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  [[ "${RUNNER_NAME:-}" == "$expected_runner" ]]
  [[ "$(id -u)" != 0 ]]
fi
export BUILD_SHA="${GITHUB_SHA:-$(git rev-parse HEAD)}"
bash lab7/scripts/validate.sh
printf 'Runner: %s; account: %s; environment: %s; revision: %s\n' \
  "${RUNNER_NAME:-manual}" "$(id -un)" "$DEPLOY_ENV" "$BUILD_SHA"
docker compose -f lab7/compose.yml up --build --force-recreate --detach --wait --wait-timeout 90
response=$(mktemp)
trap 'rm -f "$response"' EXIT
curl --fail --silent --show-error --retry 10 --retry-delay 2 --retry-connrefused \
  "http://127.0.0.1:${APP_PORT}/" --output "$response"
cmp lab7/example/index.html "$response"
container_id=$(docker compose -f lab7/compose.yml ps --quiet web)
actual_sha=$(docker inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$container_id")
[[ "$actual_sha" == "$BUILD_SHA" ]]
docker compose -f lab7/compose.yml ps
printf 'HTTP verification passed: deployed HTML matches commit %s\n' "$BUILD_SHA"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  printf '### %s\n\nRunner: `%s`\n\nCommit: `%s`\n\nURL: http://192.168.1.7:%s/\n\nHTTP 200; HTML and image revision verified.\n' \
    "$DEPLOY_ENV" "$RUNNER_NAME" "$BUILD_SHA" "$APP_PORT" >> "$GITHUB_STEP_SUMMARY"
fi
