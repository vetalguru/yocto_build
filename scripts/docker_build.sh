#!/usr/bin/env bash
#
# Build the Docker image that Yocto is built in.

set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

# BitBake refuses to run as root, and the files it makes should belong to the
# user who started the build.
[ "$(id -u)" -ne 0 ] || die "Run this as a regular user, not as root: BitBake refuses to run as root."

echo "🐳 Building Docker image '$DOCKER_IMAGE_NAME'..."
docker build \
  --tag "$DOCKER_IMAGE_NAME" \
  --build-arg "UBUNTU_VERSION=$DOCKER_UBUNTU_VERSION" \
  --build-arg "EXTRA_PACKAGES=${DOCKER_EXTRA_PACKAGES[*]}" \
  --build-arg "BUILDER_UID=$(id -u)" \
  --build-arg "BUILDER_GID=$(id -g)" \
  "${DOCKER_BUILD_ARGS[@]}" \
  "$ROOT_DIR/docker"
echo "✅ Docker image '$DOCKER_IMAGE_NAME' is ready."
