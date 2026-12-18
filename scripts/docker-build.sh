#!/usr/bin/env bash
# Builds the npm package in Docker, the same way as the CI does.
# Result: gdal3.js-<version>.tgz at the repository root.
#
# The first run takes a while (1 to 2 hours): every native dependency is
# downloaded and compiled. Later runs reuse build/native unless you delete it.
set -euo pipefail

cd "$(dirname "$0")/.."

IMAGE="${IMAGE:-gdal3js-builder}"

docker build -t "$IMAGE" docker
docker run --rm --init \
    -u "$(id -u):$(id -g)" \
    -e HOME=/tmp \
    -e SKIP_SMOKE_TEST="${SKIP_SMOKE_TEST:-0}" \
    -v "$(pwd):/src" \
    -w /src \
    "$IMAGE" ./scripts/build-package.sh
