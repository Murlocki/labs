#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "$0")/../.."
mode=${1:-}
case "$mode" in
  check) export DEPLOY_ENV="ci-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}" APP_PORT=0 ;;
  dev) export DEPLOY_ENV=dev APP_PORT=8087; expected_runner=kornilov-dev ;;
  prod) export DEPLOY_ENV=prod APP_PORT=8088; expected_runner=kornilov-deploy ;;
  *) echo 'Usage: bash lab7/medtracker/run.sh check|dev|prod' >&2; exit 2 ;;
esac
if [[ "$mode" != check && "${GITHUB_ACTIONS:-}" == true ]]; then
  [[ "${RUNNER_NAME:-}" == "$expected_runner" && "$(id -u)" != 0 ]]
fi
export BUILD_SHA="${GITHUB_SHA:-$(git rev-parse HEAD)}"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/lab7-medtracker"
mkdir -p "$config_dir"
chmod 700 "$config_dir"
config_file="$config_dir/$DEPLOY_ENV.env"
if [[ ! -e "$config_file" ]]; then
  (umask 077; python3 - "$config_file" <<'PY'
import secrets, sys
with open(sys.argv[1], 'x') as stream:
    stream.write('DB_PASSWORD=' + secrets.token_hex(24) + '\n')
    stream.write('SECRET_KEY=' + secrets.token_hex(48) + '\n')
PY
  )
fi
compose=(docker compose --env-file "$config_file" -f lab7/medtracker/compose.yml)
cleanup() {
  if [[ "$mode" == check ]]; then
    "${compose[@]}" down --volumes --remove-orphans
    rm -f "$config_file"
  fi
}
trap cleanup EXIT
bash -n lab7/medtracker/run.sh
"${compose[@]}" config --quiet
printf 'Mode: %s; runner: %s; account: %s; revision: %s\n' \
  "$mode" "${RUNNER_NAME:-manual}" "$(id -un)" "$BUILD_SHA"
"${compose[@]}" build web
if [[ "$mode" == check ]]; then
  "${compose[@]}" up --detach --wait --wait-timeout 120 db
  "${compose[@]}" run --rm --no-deps web python manage.py check
  "${compose[@]}" run --rm --no-deps web python manage.py makemigrations --check --dry-run
  "${compose[@]}" run --rm --no-deps web python manage.py test analyses --verbosity 2
  exit 0
fi
"${compose[@]}" up --detach --wait --wait-timeout 180
"${compose[@]}" exec -T web python manage.py shell -c \
  'from django.db import connection; from analyses.models import Unit; connection.ensure_connection(); assert connection.vendor == "postgresql"; assert Unit.objects.count() == 18; print("PostgreSQL connection and 18 seed units: OK")'
python3 - "$APP_PORT" <<'PY'
import re, sys, urllib.request
from pathlib import Path
source = Path('lab2/medtracker/analyses/templates/registration/login.html').read_text()
expected = re.search(r'<h1>(.*?)</h1>', source).group(1)
url = f'http://127.0.0.1:{sys.argv[1]}/accounts/login/'
with urllib.request.urlopen(url, timeout=10) as response:
    assert response.status == 200
    html = response.read().decode()
assert f'<h1>{expected}</h1>' in html
assert 'csrfmiddlewaretoken' in html
with urllib.request.urlopen(f'http://127.0.0.1:{sys.argv[1]}/static/analyses/style.css', timeout=10) as response:
    assert response.status == 200
print('HTTP 200, login heading, CSRF form and CSS: OK; heading:', expected)
PY
container=$("${compose[@]}" ps --quiet web)
actual_sha=$(docker inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$container")
[[ "$actual_sha" == "$BUILD_SHA" ]]
"${compose[@]}" ps
printf 'Deployed revision verified: %s\n' "$BUILD_SHA"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  printf 'MedTracker **%s** on `%s`\n\nRevision: `%s`\n\nURL: http://192.168.1.7:%s/accounts/login/\n\nPostgreSQL, HTTP, login form, CSS and revision checks passed.\n' \
    "$mode" "$RUNNER_NAME" "$BUILD_SHA" "$APP_PORT" >> "$GITHUB_STEP_SUMMARY"
fi
