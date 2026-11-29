#!/usr/bin/env bash
# Debian 12/13, x86-64. Keep an existing Docker installation.
set -Eeuo pipefail
if [[ "${1:-}" == --check ]]; then
  git --version
  python3 --version
  gh --version | head -n 1
  docker version --format '{{.Server.Version}}'
  docker compose version
  exit 0
fi
[[ "$EUID" == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
source /etc/os-release
[[ "$ID" == debian && "$(dpkg --print-architecture)" == amd64 ]] || {
  echo 'This installer targets Debian amd64.' >&2; exit 1;
}
missing=()
for pair in 'curl:curl' 'git:git' 'python3:python3' 'gh:gh'; do
  command -v "${pair%%:*}" >/dev/null || missing+=("${pair#*:}")
done
if ((${#missing[@]})); then
  apt-get update
  apt-get install -y --no-upgrade ca-certificates "${missing[@]}"
fi
if ! command -v docker >/dev/null || ! docker compose version >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  cat > /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: ${VERSION_CODENAME}
Components: stable
Architectures: amd64
Signed-By: /etc/apt/keyrings/docker.asc
EOF
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker
bash "$0" --check
