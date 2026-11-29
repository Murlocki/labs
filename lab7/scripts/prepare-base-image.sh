#!/usr/bin/env bash
# Prepare the exact nginx base used by the checked Dockerfile.
set -Eeuo pipefail
[[ "$EUID" == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
index=583b7f2fce1cdb8da5ad5c39ebd3c33b98b87d493190e548bdee1fa8c619c311
manifest=bb8f722b4be005fcd7827816a136ab779fd40185d85b5171be915cc7fc0575c7
reference="nginx:stable-alpine@sha256:$index"
if docker image inspect "nginx@sha256:$index" >/dev/null 2>&1 || \
   docker image inspect "nginx@sha256:$manifest" >/dev/null 2>&1; then
  echo 'The pinned nginx base is already available in Docker.'
  exit 0
fi
if [[ "${1:-}" == --check ]]; then
  echo 'The pinned nginx base is not available in Docker.' >&2
  exit 1
fi
if command -v k3s >/dev/null && \
   k3s ctr -n k8s.io content get "sha256:$manifest" >/dev/null 2>&1; then
  cache=/var/cache/lab7-runner
  install -d -m 0755 "$cache"
  k3s ctr -n k8s.io images export --platform linux/amd64 "$cache/nginx-k3s.tar" \
    "docker.io/library/nginx@sha256:$index"
  # k3s caches the image for this node, not the optional attestation manifests.
  # Keep the immutable amd64 manifest and its original layer blobs in the archive.
  python3 - "$cache/nginx-k3s.tar" "$cache/nginx-amd64.tar" "$index" "$manifest" <<'PY'
import io, json, sys, tarfile
with tarfile.open(sys.argv[1]) as source:
    top = json.load(source.extractfile('index.json'))
    original = top['manifests'][0]
    assert original['digest'] == 'sha256:' + sys.argv[3]
    index = json.load(source.extractfile('blobs/sha256/' + sys.argv[3]))
    selected = next(item for item in index['manifests']
                    if item.get('platform', {}).get('os') == 'linux'
                    and item.get('platform', {}).get('architecture') == 'amd64')
    assert selected['digest'] == 'sha256:' + sys.argv[4]
    selected['annotations'] = dict(original.get('annotations', {}))
    selected['annotations']['io.containerd.image.name'] = 'docker.io/library/nginx:stable-alpine'
    selected['annotations']['org.opencontainers.image.ref.name'] = 'stable-alpine'
    top['manifests'] = [selected]
    data = json.dumps(top).encode()
    with tarfile.open(sys.argv[2], 'w') as target:
        for item in source.getmembers():
            if item.name == 'index.json':
                item.size = len(data)
                target.addfile(item, io.BytesIO(data))
            else:
                target.addfile(item, source.extractfile(item) if item.isfile() else None)
PY
  docker load --input "$cache/nginx-amd64.tar"
else
  docker pull --platform linux/amd64 "$reference"
fi
docker image inspect "nginx@sha256:$index" >/dev/null 2>&1 || \
  docker image inspect "nginx@sha256:$manifest" >/dev/null
echo 'The pinned nginx base is ready.'
