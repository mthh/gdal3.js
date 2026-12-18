#!/usr/bin/env bash
# Builds the npm package of this fork (gdal3.js-<version>.tgz at the repository root),
# then runs the smoke test against the packed tarball.
#
# Meant to run inside the image built from docker/Dockerfile:
#   ./scripts/docker-build.sh            (local machine)
#   .github/workflows/release.yml        (GitHub Actions)
#
# Environment:
#   SKIP_SMOKE_TEST=1   do not run the smoke test
set -euo pipefail

cd "$(dirname "$0")/.."
REPO_DIR="$(pwd)"

echo "Toolchain: node $(node --version), pnpm $(pnpm --version), $(emcc --version | head -1)"

echo "::group::JS dependencies"
# --ignore-scripts: the package build only needs Rollup/Babel. The install scripts
# only download browsers for the upstream tests (puppeteer's Chrome, PhantomJS through
# karma-phantomjs-launcher), and puppeteer's one was seen hanging after its download.
pnpm install --frozen-lockfile --ignore-scripts
echo "::endgroup::"

echo "::group::Native build (Emscripten)"
make
echo "::endgroup::"

echo "::group::JS bundles (Rollup)"
pnpm run build-src
echo "::endgroup::"

echo "::group::npm pack"
rm -rf dist/package
mkdir -p dist
cp -r build/package dist/package
rm -f gdal3.js-*.tgz
npm pack
TARBALL="$(ls gdal3.js-*.tgz)"
ls -lh "$TARBALL" dist/package
echo "::endgroup::"

if [ "${SKIP_SMOKE_TEST:-0}" != "1" ]; then
    echo "::group::Smoke test"
    SMOKE_DIR="$(mktemp -d)"
    (cd "$SMOKE_DIR" && npm init -y >/dev/null && npm install --no-audit --no-fund "$REPO_DIR/$TARBALL")
    node scripts/smoke-test.cjs "$SMOKE_DIR"
    rm -rf "$SMOKE_DIR"
    echo "::endgroup::"
fi

echo "Package ready: $TARBALL"
