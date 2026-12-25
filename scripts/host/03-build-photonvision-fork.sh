#!/usr/bin/env bash
# Build our 2027 PhotonVision fork (Spectrum3847/photonvision, branch spectrum-2027) as a
# linuxarm64 jar, on the x86-64 host. No sudo: Node 24, pnpm 11 and Temurin 25 (pinned below) go
# in ~/build/tools.
#
# Robot code must use PhotonLib built from the same fork (README, "Versions must match").
set -euo pipefail

FORK_URL=https://github.com/Spectrum3847/photonvision.git
FORK_SHA=f67b1771396ed1203f1e17594f3795c718c29b7a   # spectrum-2027, 2026-12-07
BUILD=$HOME/build
SRC=$BUILD/photonvision-2027
T=$BUILD/tools
REPO_ROOT=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$REPO_ROOT/out

mkdir -p "$T" "$OUT"

# Pinned, with their published SHA-256s, so a rebuild months later gets the same tools.
# (Moving one: change the version and the hash together.)
NODE_VERSION=v24.24.0
NODE_SHA256=e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17
JDK_VERSION=25.0.5.1+2
JDK_SHA256=760f91b22c3efc9bd1b64ff950598231be82928cc807e30691a0e7a2995a62c0
PNPM_VERSION=11.0.9   # the fork's photon-server/build.gradle
if [[ $("$T/node/bin/node" --version 2>/dev/null) != "$NODE_VERSION" ]]; then
  echo "==> Installing Node $NODE_VERSION to $T"
  tarball=node-$NODE_VERSION-linux-x64.tar.xz
  (cd "$T" && curl -fsSLO "https://nodejs.org/dist/$NODE_VERSION/$tarball" \
    && echo "$NODE_SHA256  $tarball" | sha256sum -c - \
    && tar xf "$tarball" && ln -sfn "${tarball%.tar.xz}" node)
fi
if ! grep -qsx "JAVA_RUNTIME_VERSION=\"$JDK_VERSION-LTS\"" "$T/jdk25/release"; then
  echo "==> Installing Temurin JDK $JDK_VERSION to $T"
  curl -fsSL -o "$T/jdk25.tar.gz" \
    "https://github.com/adoptium/temurin25-binaries/releases/download/jdk-${JDK_VERSION/+/%2B}/OpenJDK25U-jdk_x64_linux_hotspot_${JDK_VERSION/+/_}.tar.gz"
  echo "$JDK_SHA256  $T/jdk25.tar.gz" | sha256sum -c -
  rm -rf "$T/jdk25" && mkdir -p "$T/jdk25" && tar xf "$T/jdk25.tar.gz" -C "$T/jdk25" --strip-components=1
fi

export PATH=$T/node/bin:$T/jdk25/bin:$PATH
export JAVA_HOME=$T/jdk25
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
corepack enable --install-directory "$T/node/bin"
corepack prepare "pnpm@$PNPM_VERSION" --activate
echo "node $(node --version), pnpm $(pnpm --version), $(java -version 2>&1 | head -1)"

if [[ ! -d $SRC/.git ]]; then
  git clone --filter=blob:none "$FORK_URL" "$SRC"
fi
cd "$SRC"
git fetch -q origin
git checkout -q -f "$FORK_SHA"
git clean -fdq   # drop the training site copied in by an earlier run (ignored build caches stay)
# The training site (training/) is the sidebar's Documentation page: DocsView frames docs/index.html.
# Upstream CI fills docs/ with its Sphinx manual; we ship our course instead (works offline).
mkdir -p photon-client/public/docs
tar -C "$REPO_ROOT/training" --exclude=tools --exclude=README.md --exclude=.nojekyll -cf - . \
  | tar -C photon-client/public/docs -xf -
# Upstream tags give the jar its version string; setup-jetson.sh picks the jar by its v2027.
git fetch -q --tags https://github.com/PhotonVision/photonvision.git || true

./gradlew installArm64Toolchain
./gradlew photon-targeting:jar photon-server:shadowJar -PArchOverride=linuxarm64

jar=$(ls -t photon-server/build/libs/photonvision-*-linuxarm64.jar | head -1)
cp "$jar" "$OUT/"
echo
echo "Built: $OUT/$(basename "$jar")"
