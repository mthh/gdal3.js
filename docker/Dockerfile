# Build environment for this fork of gdal3.js (GDAL 3.13 + Arrow/Parquet, vector only).
#
# Emscripten 3.1.58 is the version used by Pyodide 0.26/0.27, which is what
# Apache Arrow tests its Emscripten build with (Arrow needs C++20).
FROM emscripten/emsdk:3.1.58

ARG CMAKE_VERSION=3.31.6

# - wget/sqlite3/autotools: used by the Makefile (sqlite3 CLI generates PROJ's proj.db)
# - Ninja: Arrow build
# - CMake >= 3.25 (required by Arrow), from Kitware's release binaries
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      wget ca-certificates sqlite3 pkg-config autoconf automake libtool make xz-utils bzip2 ninja-build \
 && rm -rf /var/lib/apt/lists/* \
 && wget -qO- "https://github.com/Kitware/CMake/releases/download/v${CMAKE_VERSION}/cmake-${CMAKE_VERSION}-linux-x86_64.tar.gz" \
      | tar -xz --strip-components=1 -C /usr/local

# Node.js 20 for the JS toolchain (Rollup 4, pnpm 8). Emscripten keeps using its own Node.
# The emsdk image puts its Node 16 first in PATH: put /usr/local/bin first *before*
# running npm (its shebang is "env node"), and install pnpm with an explicit prefix.
COPY --from=node:20-bookworm-slim /usr/local/bin/node /usr/local/bin/node
COPY --from=node:20-bookworm-slim /usr/local/lib/node_modules /usr/local/lib/node_modules
ENV PATH="/usr/local/bin:${PATH}"
RUN ln -sf ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -sf ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
 && npm install -g --prefix /usr/local pnpm@8 \
 && echo "node $(node --version), npm $(npm --version), pnpm $(pnpm --version)" \
 && test "$(command -v pnpm)" = /usr/local/bin/pnpm \
 && node --version | grep -q '^v20\.'

# The build runs as the calling user (docker run -u): Emscripten must be able to
# add the system libraries it builds on demand (e.g. libc++ with exceptions) to its cache.
RUN mkdir -p /emsdk/upstream/emscripten/cache && chmod -R a+rwX /emsdk/upstream/emscripten/cache

WORKDIR /src
