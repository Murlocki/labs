#!/usr/bin/env bash
# Run on the Debian VM. Existing registered runners are not reconfigured.
set -Eeuo pipefail
[[ "$EUID" == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
[[ "$(uname -m)" == x86_64 ]] || { echo 'Expected Linux x86-64.' >&2; exit 1; }
repository=Murlocki/labs
version=2.338.2
checksum=baebf204307bac6193480852732f0aba2ae97b6c5597c244f4d5558390147c40
archive="/var/cache/lab7-runner/actions-runner-linux-x64-${version}.tar.gz"
check_config() {
  python3 - "$1/.runner" "$repository" "$2" <<'PY'
import json, sys
with open(sys.argv[1], encoding='utf-8-sig') as stream:
    runner = json.load(stream)
assert runner['agentName'] == sys.argv[3], 'Unexpected existing runner name'
assert runner['gitHubUrl'].rstrip('/').lower() == ('https://github.com/' + sys.argv[2]).lower(), 'Runner belongs to another repository'
PY
}
if [[ "${1:-}" == --check ]]; then
  for role in dev deploy; do
    check_config "/opt/lab7-runners/$role" "kornilov-$role"
    systemctl show "actions.runner.Murlocki-labs.kornilov-$role.service" -p Id -p User -p ActiveState
    systemctl is-active --quiet "actions.runner.Murlocki-labs.kornilov-$role.service"
    runuser -u "lab7-$role" -- docker version --format '{{.Server.Version}}'
  done
  exit 0
fi
umask 077
for command in gh curl python3 docker; do command -v "$command" >/dev/null; done
docker info >/dev/null
install -d -m 0755 /opt/lab7-runners /var/cache/lab7-runner

ensure_archive() {
  if [[ -f "$archive" ]] && printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check --status; then
    return
  fi
  curl --fail --location --retry 3 \
    "https://github.com/actions/runner/releases/download/v${version}/actions-runner-linux-x64-${version}.tar.gz" \
    --output "$archive"
  printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check
}

for role in dev deploy; do
  account="lab7-$role"
  name="kornilov-$role"
  directory="/opt/lab7-runners/$role"
  label=devrunner
  [[ "$role" != deploy ]] || label=deployrunner
  if [[ ! -f "$directory/.runner" ]]; then
    [[ -n "${GH_TOKEN:-}" ]] || {
      echo 'Export GH_TOKEN from gh auth token and preserve it with sudo.' >&2; exit 1;
    }
    # Verify access before changing the host.
    gh api "repos/$repository/actions/runners" >/dev/null
    ensure_archive
    id -u "$account" >/dev/null 2>&1 || \
      useradd --system --create-home --home-dir "/var/lib/$account" --shell /bin/bash "$account"
    usermod -aG docker "$account"
    install -d -o "$account" -g "$account" -m 0755 "$directory"
    tar -xzf "$archive" -C "$directory"
    chown -R "$account:$account" "$directory"
    (cd "$directory" && ./bin/installdependencies.sh)
    registration_token=$(gh api --method POST "repos/$repository/actions/runners/registration-token" --jq .token)
    runuser -u "$account" -- "$directory/config.sh" --unattended \
      --url "https://github.com/$repository" --token "$registration_token" \
      --name "$name" --labels "lab7,$label" --work _work
    unset registration_token
  fi
  check_config "$directory" "$name"
  service="actions.runner.Murlocki-labs.${name}.service"
  if [[ ! -f "/etc/systemd/system/$service" ]]; then
    (cd "$directory" && ./svc.sh install "$account")
  fi
  if ! systemctl is-active --quiet "$service"; then
    (cd "$directory" && ./svc.sh start)
  fi
  runuser -u "$account" -- docker version --format '{{.Server.Version}}'
  systemctl show "$service" -p Id -p User -p ActiveState
done
